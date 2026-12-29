///|
let violation_trace =
  #|{"version":1,"seq":1,"event_id":"e1","type":"task_started","task_id":"A","epoch":1}
  #|{"version":1,"seq":2,"event_id":"e2","type":"human_takeover","epoch":2}
  #|{"version":1,"seq":3,"event_id":"e3","type":"effect_attempted","task_id":"A","attempt_id":"a1","epoch":1}
  #|{"version":1,"seq":4,"event_id":"e4","type":"effect_committed","task_id":"A","attempt_id":"a1","epoch":1}

///|
fn expect_issue(
  report : @agenttracecheck.Report,
  code : String,
  line : Int32?,
) -> Unit raise {
  guard report.diagnostic is Some(d) else { fail("missing diagnostic \{code}") }
  @test.assert_eq(d.rule.code(), code)
  @test.assert_eq(d.at.line, line)
  @test.assert_eq(
    report.status.exit_code(),
    if code.has_prefix("I") {
      2
    } else {
      1
    },
  )
}

///|
test "commit fails at its own line, even with a malformed suffix" {
  let report = @agenttracecheck.validate(violation_trace + "\nnot json")
  expect_issue(report, "R001", Some(4))
  @test.assert_eq(report.accepted_events, 3)
  @test.assert_eq(report.committed, 0)
  let encoded = report.to_json().stringify()
  let expected =
    #|{"report_version":1,"status":"violation","exit_code":1,"accepted_events":3,"mode":"manual","epoch":2,"tasks":1,"attempts":1,"committed":0,"denied":0,"diagnostic":{"rule":"R001","reason":"effect committed during human control","line":4,"seq":4,"event_id":"e4","type":"effect_committed","task_id":"A","attempt_id":"a1","epoch":1,"related_line":1}}
  @test.assert_eq(encoded, expected)
  assert_true(@json.valid(encoded))
  assert_true(report.human().contains("VIOLATION R001 at line 4"))
  assert_true(report.human().contains("task_id=A attempt_id=a1"))
  assert_true(report.human().contains("related line 1"))
}

///|
test "every byte split yields the same result, including CRLF and EOF without LF" {
  let safe = violation_trace.replace(
    old="effect_committed",
    new="effect_denied",
  )
  let passed = @agenttracecheck.validate(safe)
  @test.assert_eq(passed.status.exit_code(), 0)
  @test.assert_eq(passed.denied, 1)
  @test.assert_eq(passed.accepted_events, 4)
  assert_true(passed.to_json().stringify().contains("\"diagnostic\":null"))
  for trace in [safe, violation_trace] {
    let expected = @agenttracecheck.validate(trace).to_json().stringify()
    let bytes = @utf8.encode(trace.replace_all(old="\n", new="\r\n") + "\r\n")
    for split in 0..<=bytes.length() {
      let checker = @agenttracecheck.Checker()
      ignore(checker.feed(bytes[:split]))
      ignore(checker.feed(bytes[split:]))
      @test.assert_eq(checker.finish().to_json().stringify(), expected)
      assert_false(checker.feed(b"bogus\n"))
      @test.assert_eq(checker.finish().to_json().stringify(), expected)
    }
  }
}

///|
test "blank, malformed and misordered rows never disappear" {
  expect_issue(@agenttracecheck.validate(""), "I009", None)
  for row in ["", "  ", "\t", "{}", "{"] {
    let report = @agenttracecheck.validate(
      start_row + "\n" + row + "\n" + violation_trace,
    )
    expect_issue(report, if row == "{}" { "I004" } else { "I001" }, Some(2))
  }
  let gap = violation_trace.replace(old="\"seq\":2", new="\"seq\":3")
  expect_issue(@agenttracecheck.validate(gap), "I010", Some(2))
  expect_issue(
    @agenttracecheck.validate(violation_trace + "\n\n"),
    "R001",
    Some(4),
  )
  expect_issue(@agenttracecheck.validate(start_row + "\n\n"), "I001", Some(2))
}

///|
test "invalid encoding is local to its line and cannot mask an earlier violation" {
  for bad in [b"\xff", b"\xc0\x80", b"\xef\xbb\xbf{}", b"\xe4\xb8"] {
    let checker = @agenttracecheck.Checker()
    assert_true(checker.feed(@utf8.encode(start_row + "\n")))
    ignore(checker.feed(bad))
    expect_issue(checker.finish(), "I008", Some(2))
  }
  let checker = @agenttracecheck.Checker()
  assert_false(checker.feed(@utf8.encode(violation_trace + "\n") + b"\xff\n"))
  expect_issue(checker.finish(), "R001", Some(4))
}

///|
test "line size cap includes buffered fragments and excludes LF" {
  let row = @utf8.encode(start_row)
  let pad = b" ".repeat(65536 - row.length())
  let ok = @agenttracecheck.Checker()
  assert_true(ok.feed(row))
  assert_true(ok.feed(pad))
  assert_true(ok.feed(b"\n"))
  @test.assert_eq(ok.finish().status.exit_code(), 0)
  let large = @agenttracecheck.Checker()
  assert_true(large.feed(row))
  assert_true(large.feed(pad))
  assert_false(large.feed(b" \n"))
  expect_issue(large.finish(), "I021", Some(1))
}

///|
test "chunk boundaries never split a multibyte UTF-8 character into two errors" {
  let row = @utf8.encode(start_row.replace(old="A", new="任务"))
  let checker = @agenttracecheck.Checker()
  for i in 0..<row.length() {
    assert_true(checker.feed(row[i:i + 1]))
  }
  // Valid UTF-8, outside the v1 ID alphabet.
  expect_issue(checker.finish(), "I005", Some(1))
}

///|
test "a partial malformed line fails when the delimiter arrives, before later rows" {
  let checker = @agenttracecheck.Checker()
  assert_true(checker.feed(@utf8.encode(start_row + "\n{\"version\":1,")))
  assert_false(checker.feed(@utf8.encode("\n" + violation_trace)))
  let report = checker.finish()
  expect_issue(report, "I001", Some(2))
  assert_true(report.human().has_prefix("INVALID I001 at line 2"))
  @test.assert_eq(report.accepted_events, 1)
}
