///|
fn advance(state : State, epoch : Int32, action : Action) -> State raise {
  let seq = state.accepted_events() + 1
  match state.step({ seq, event_id: "e\{seq}", epoch, action, }) {
    Ok(next) => next
    Err(problem) => fail("\{problem.rule.code()} \{problem.reason}")
  }
}

///|
fn rejects(
  state : State,
  epoch : Int32,
  action : Action,
  code : String,
  number? : Int32,
  id? : String,
) -> Diagnostic raise {
  let line = state.accepted_events() + 1
  let seq = number.unwrap_or(line)
  let event_id = id.unwrap_or("e\{line}")
  guard state.step({ seq, event_id, epoch, action, }) is Err(problem) else {
    fail("expected \{code} at line \{line}")
  }
  @test.assert_eq(problem.rule.code(), code)
  @test.assert_eq(problem.at.line, Some(line))
  @test.assert_eq(problem.at.seq, Some(seq))
  problem
}

///|
test "sequence is physical, IDs are unique, failed branches never affect a prefix" {
  let initial = State::initial()
  let a = advance(initial, 1, TaskStarted("A"))
  for seq in [1, 3, 17] {
    ignore(rejects(a, 1, TaskStarted("B"), "I010", number=seq))
  }
  let duplicate = rejects(a, 1, TaskStarted("B"), "I011", id="e1")
  @test.assert_eq(duplicate.related_line, Some(1))
  let b = advance(a, 1, TaskStarted("B"))
  @test.assert_eq(b.accepted_events(), 2)
  @test.assert_eq(a.accepted_events(), 1)
  @test.assert_eq(initial.accepted_events(), 0)
  @test.assert_eq(advance(a, 2, HumanTakeover).epoch, 2)
  @test.assert_eq(a.epoch, 1)
}

///|
test "authority alternates with exact increments and task grants cannot be rebound" {
  let a = advance(State::initial(), 1, TaskStarted("A"))
  ignore(rejects(a, 2, AutomationResumed, "I012"))
  ignore(rejects(a, 2, TaskStarted("B"), "I013"))
  for epoch in [1, 3] {
    ignore(rejects(a, epoch, HumanTakeover, "I013"))
  }
  let manual = advance(a, 2, HumanTakeover)
  assert_true(manual.mode is Manual)
  ignore(rejects(manual, 3, HumanTakeover, "I012"))
  ignore(rejects(manual, 2, TaskStarted("B"), "I012"))
  ignore(rejects(manual, 2, AutomationResumed, "I013"))
  let resumed = advance(manual, 3, AutomationResumed)
  assert_true(resumed.mode is Automatic)
  @test.assert_eq(
    rejects(resumed, 3, TaskStarted("A"), "I014").related_line,
    Some(1),
  )
  ignore(rejects(resumed, 1, TaskStarted("B"), "I013"))
  @test.assert_eq(advance(resumed, 3, TaskStarted("B")).epoch, 3)
}

///|
test "denial is harmless, takeover and resume never reauthorize previous tasks" {
  let attempt = EffectAttempted(task_id="A", attempt_id="a1")
  let commit = EffectCommitted(task_id="A", attempt_id="a1")
  let deny = EffectDenied(task_id="A", attempt_id="a1")
  for action in [attempt, commit, deny] {
    ignore(rejects(State::initial(), 1, action, "I015"))
  }
  let a = advance(State::initial(), 1, TaskStarted("A"))
  let manual = advance(a, 2, HumanTakeover)
  let pending = advance(manual, 1, attempt)
  ignore(advance(pending, 1, deny))
  ignore(rejects(manual, 2, attempt, "I013"))
  ignore(rejects(pending, 1, commit, "R001"))
  let resumed = advance(pending, 3, AutomationResumed)
  ignore(advance(resumed, 1, deny))
  for epoch in [1, 3] {
    let error = rejects(resumed, epoch, commit, "R002")
    @test.assert_eq(error.at.task_id, Some("A"))
    @test.assert_eq(error.related_line, Some(1))
  }
  let b = advance(resumed, 3, TaskStarted("B"))
  let tried = advance(b, 3, EffectAttempted(task_id="B", attempt_id="b1"))
  let done = advance(tried, 3, EffectCommitted(task_id="B", attempt_id="b1"))
  ignore(advance(done, 1, deny))
}

///|
test "a valid attempt grants no right to commit after a later handoff" {
  let a = advance(State::initial(), 1, TaskStarted("A"))
  let tried = advance(a, 1, EffectAttempted(task_id="A", attempt_id="first"))
  let commit = EffectCommitted(task_id="A", attempt_id="first")
  ignore(advance(tried, 1, commit))
  let manual = advance(tried, 2, HumanTakeover)
  ignore(rejects(manual, 1, commit, "R001"))
  let resumed = advance(manual, 3, AutomationResumed)
  ignore(rejects(resumed, 1, commit, "R002"))
}
