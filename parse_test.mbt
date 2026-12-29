///|
let start_row =
  #|{"version":1,"seq":1,"event_id":"e1","type":"task_started","task_id":"A","epoch":1}

///|
fn parse_problem(
  row : StringView,
  code : String,
) -> @agenttracecheck.Diagnostic raise {
  guard @agenttracecheck.parse_event(row, line=19) is Err(problem) else {
    fail("unexpectedly accepted an invalid row")
  }
  @test.assert_eq(problem.rule.code(), code)
  @test.assert_eq(problem.at.line, Some(19))
  problem
}

///|
test "parse each action with the mandated shape" {
  for
    (row, kind) in [
      (start_row, "task_started"),
      (
        "{\"version\":1,\"seq\":2,\"event_id\":\"e2\",\"type\":\"human_takeover\",\"epoch\":2}",
        "human_takeover",
      ),
      (
        "{\"version\":1,\"seq\":3,\"event_id\":\"e3\",\"type\":\"automation_resumed\",\"epoch\":3}",
        "automation_resumed",
      ),
    ] {
    guard @agenttracecheck.parse_event(row, line=1) is Ok(event) else {
      fail("failed to decode \{kind}")
    }
    @test.assert_eq(event.action.type_name(), kind)
    @test.assert_eq(event.epoch, event.seq)
    @test.assert_eq(event.event_id, "e\{event.seq}")
  }
  for kind in ["effect_attempted", "effect_denied", "effect_committed"] {
    let row = start_row
      .replace(old="task_started", new=kind)
      .replace(old="}", new=",\"attempt_id\":\"x/1:._-\"}")
    guard @agenttracecheck.parse_event(row, line=3) is Ok(event) else {
      fail("failed to decode \{kind}")
    }
    @test.assert_eq(event.action.type_name(), kind)
    @test.assert_eq(event.action.task_id(), Some("A"))
    @test.assert_eq(event.action.attempt_id(), Some("x/1:._-"))
  }
}

///|
test "malformed input, duplicate decoded keys and unknown version or action" {
  for
    row in [
      "",
      " ",
      "\t",
      "{",
      "[]",
      "null",
      "true",
      "{} {}",
      start_row + "\n{}",
    ] {
    ignore(parse_problem(row, "I001"))
  }
  ignore(parse_problem("{\"seq\":1,\"\\u0073eq\":2}", "I002"))
  ignore(
    parse_problem(
      start_row.replace(old="\"version\":1", new="\"version\":2"),
      "I003",
    ),
  )
  ignore(
    parse_problem(start_row.replace(old="task_started", new="unknown"), "I007"),
  )
}

///|
test "no lossy conversion of numbers, booleans, strings or null" {
  for
    token in [
      "0", "-1", "1.0", "1e0", "1.00000000000000001", "2147483648", "1e999", "\"1\"",
      "true", "null",
    ] {
    let row = start_row.replace(old="\"seq\":1", new="\"seq\":\{token}")
    let problem = parse_problem(row, "I005")
    @test.assert_eq(problem.at.seq, None)
    @test.assert_eq(problem.at.task_id, Some("A"))
  }
  let max = start_row.replace(old="\"seq\":1", new="\"seq\":2147483647")
  guard @agenttracecheck.parse_event(max, line=1) is Ok(event) else {
    fail("Int32 maximum")
  }
  @test.assert_eq(event.seq, 2147483647)
}

///|
test "required fields are scoped to the action and partial diagnostics retain safe IDs" {
  for key in ["version", "seq", "event_id", "type", "task_id", "epoch"] {
    let row = start_row.replace(old="\"\{key}\"", new="\"missing\"")
    let problem = parse_problem(row, "I004")
    assert_true(problem.reason.contains(key))
  }
  let without_attempt = start_row.replace(
    old="task_started",
    new="effect_attempted",
  )
  let err = parse_problem(without_attempt, "I004")
  @test.assert_eq(err.at.event_id, Some("e1"))
  @test.assert_eq(err.at.attempt_id, None)
  @test.assert_eq(err.at.task_id, Some("A"))
  ignore(
    parse_problem(
      start_row.replace(old="task_started", new="human_takeover"),
      "I006",
    ),
  )
  ignore(
    parse_problem(start_row.replace(old="}", new=",\"unknown\":null}"), "I006"),
  )
}

///|
test "ID boundaries and control characters" {
  for id in ["", " ", "A B", "A\\nB", "\\u001b", "a".repeat(129)] {
    let problem = parse_problem(
      start_row.replace(old="\"A\"", new="\"\{id}\""),
      "I005",
    )
    @test.assert_eq(problem.at.task_id, None)
  }
  let row = start_row.replace(old="A", new="Z".repeat(128))
  assert_true(@agenttracecheck.parse_event(row, line=1) is Ok(_))
}
