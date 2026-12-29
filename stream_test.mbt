///|
test "long replay retains the first event ID across many successful commits" {
  let checker = @agenttracecheck.Checker()
  for i in 0..<4096 {
    let seq = i * 3 + 1
    let rows =
      $|{"version":1,"seq":\{seq},"event_id":"s\{i}","type":"task_started","epoch":1,"task_id":"T\{i}"}
      $|{"version":1,"seq":\{seq + 1},"event_id":"a\{i}","type":"effect_attempted","epoch":1,"task_id":"T\{i}","attempt_id":"x\{i}"}
      $|{"version":1,"seq":\{seq + 2},"event_id":"c\{i}","type":"effect_committed","epoch":1,"task_id":"T\{i}","attempt_id":"x\{i}"}
    assert_true(checker.feed(@utf8.encode(rows + "\n")))
  }
  let duplicate =
    #|{"version":1,"seq":12289,"event_id":"s0","type":"human_takeover","epoch":2}
  ignore(checker.feed(@utf8.encode(duplicate)))
  let report = checker.finish()
  expect_issue(report, "I011", Some(12289))
  @test.assert_eq(report.accepted_events, 12288)
  @test.assert_eq(report.committed, 4096)
  guard report.diagnostic is Some(problem) else { fail("missing duplicate") }
  @test.assert_eq(problem.related_line, Some(1))
}

///|
test "repeated runs are byte stable even with multiple pending attempts" {
  let trace =
    #|{"version":1,"seq":1,"event_id":"s","type":"task_started","task_id":"A","epoch":1}
    #|{"version":1,"seq":2,"event_id":"a","type":"effect_attempted","task_id":"A","attempt_id":"z","epoch":1}
    #|{"version":1,"seq":3,"event_id":"b","type":"effect_attempted","task_id":"A","attempt_id":"a","epoch":1}
  let first = @agenttracecheck.validate(trace)
  expect_issue(first, "I020", Some(2))
  for _ in 0..<50 {
    let next = @agenttracecheck.validate(trace)
    @test.assert_eq(next.human(), first.human())
    @test.assert_eq(next.to_json().stringify(), first.to_json().stringify())
  }
}
