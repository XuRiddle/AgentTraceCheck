///|
fn tried(task : String, id : String) -> Action {
  EffectAttempted(task_id=task, attempt_id=id)
}

///|
fn denied(task : String, id : String) -> Action {
  EffectDenied(task_id=task, attempt_id=id)
}

///|
fn committed(task : String, id : String) -> Action {
  EffectCommitted(task_id=task, attempt_id=id)
}

///|
test "unknown, mismatched and reused attempts are rejected before a result can attach" {
  let a = advance(State::initial(), 1, TaskStarted("A"))
  let b = advance(a, 1, TaskStarted("B"))
  for outcome in [committed("A", "x"), denied("A", "x")] {
    ignore(rejects(b, 1, outcome, "I017"))
  }
  let x = advance(b, 1, tried("A", "x"))
  for task in ["A", "B"] {
    @test.assert_eq(
      rejects(x, 1, tried(task, "x"), "I016").related_line,
      Some(3),
    )
  }
  for outcome in [committed("B", "x"), denied("B", "x")] {
    @test.assert_eq(rejects(x, 1, outcome, "I018").related_line, Some(3))
  }
  let closed = advance(x, 1, denied("A", "x"))
  ignore(rejects(closed, 1, tried("B", "x"), "I016"))
  ignore(rejects(closed, 1, denied("A", "x"), "I019"))
  ignore(rejects(closed, 1, committed("A", "x"), "R004"))
  let retry = advance(closed, 1, tried("A", "y"))
  let done = advance(retry, 1, committed("A", "y"))
  @test.assert_eq(done.committed, 1)
  @test.assert_eq(done.denied, 1)
  assert_true(done.check_end() is None)
}

///|
test "one effective commit per task, including interleaved and late retries" {
  let a = advance(State::initial(), 1, TaskStarted("A"))
  let x = advance(a, 1, tried("A", "x"))
  let xy = advance(x, 1, tried("A", "y"))
  let done = advance(xy, 1, committed("A", "y"))
  for id in ["x", "y"] {
    let problem = rejects(done, 1, committed("A", id), "R003")
    @test.assert_eq(problem.related_line, Some(4))
  }
  ignore(rejects(done, 1, denied("A", "y"), "I019"))
  let cleaned = advance(done, 1, denied("A", "x"))
  let retry = advance(cleaned, 1, tried("A", "z"))
  ignore(rejects(retry, 1, committed("A", "z"), "R003"))
  let safe = advance(retry, 1, denied("A", "z"))
  assert_true(safe.check_end() is None)
  @test.assert_eq(safe.committed, 1)
  @test.assert_eq(safe.denied, 2)
}

///|
test "EOF reports the earliest unresolved opening without depending on hash order" {
  guard State::initial().check_end() is Some(empty) else { fail("empty trace") }
  @test.assert_eq(empty.rule.code(), "I009")
  let a = advance(State::initial(), 1, TaskStarted("A"))
  assert_true(a.check_end() is None)
  let b = advance(a, 1, TaskStarted("B"))
  let first = advance(b, 1, tried("A", "z-last-lexically"))
  let second = advance(first, 1, tried("B", "a-first-lexically"))
  let third = advance(second, 1, tried("B", "another"))
  let closed = advance(third, 1, denied("A", "z-last-lexically"))
  guard third.check_end() is Some(before) && closed.check_end() is Some(after) else {
    fail("pending attempt")
  }
  @test.assert_eq(before.rule.code(), "I020")
  @test.assert_eq(before.at.line, Some(3))
  @test.assert_eq(after.at.line, Some(4))
  @test.assert_eq(after.at.attempt_id, Some("a-first-lexically"))
  let settled = advance(
    advance(closed, 1, committed("B", "another")),
    1,
    denied("B", "a-first-lexically"),
  )
  assert_true(settled.check_end() is None)
}
