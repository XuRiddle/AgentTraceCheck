///|
/// Independent oracle for a single action: an automated grant survives iff
/// there are zero control changes between its start and the final effect.
/// Enumerate where the attempt falls, including before the first takeover.
test "all legal placements of one task and attempt across up to six handoffs" {
  let mut checked = 0
  for changes in 0..<=6 {
    for start in 0..<=changes {
      if start % 2 != 0 {
        continue
      }
      for attempt in start..<=changes {
        let mut state = State::initial()
        let grant = start + 1
        for phase in 0..<=changes {
          if phase > 0 {
            let control = if phase % 2 == 1 {
              HumanTakeover
            } else {
              AutomationResumed
            }
            state = advance(state, phase + 1, control)
          }
          if phase == start {
            state = advance(state, grant, TaskStarted("A"))
          }
          if phase == attempt {
            state = advance(state, grant, tried("A", "x"))
          }
        }
        let safe = advance(state, grant, denied("A", "x"))
        assert_true(safe.check_end() is None)
        @test.assert_eq(safe.committed, 0)
        @test.assert_eq(safe.denied, 1)
        let effect = committed("A", "x")
        if start == changes {
          let valid = advance(state, grant, effect)
          @test.assert_eq(valid.committed, 1)
          assert_true(valid.check_end() is None)
        } else {
          let expected = if changes % 2 == 1 { "R001" } else { "R002" }
          for declared in [grant, changes + 1] {
            let problem = rejects(state, declared, effect, expected)
            @test.assert_eq(problem.related_line, Some(start + 1))
          }
        }
        checked += 1
      }
    }
  }
  @test.assert_eq(checked, 50)
}

///|
test "v1 sequence and grant counters fail closed at the Int32 limit" {
  // Inject only the counters to exercise the arithmetic at the boundary.
  // This is not a replay of billions of rows.
  let boundary = {
    ..State::initial(),
    last_seq: 2147483646,
    epoch: 2147483647,
  }
  let change = rejects(boundary, 1, HumanTakeover, "I013")
  @test.assert_eq(change.at.line, Some(2147483647))
  let last = advance(boundary, 2147483647, TaskStarted("last"))
  @test.assert_eq(last.accepted_events(), 2147483647)
  let wrapped : Event = {
    seq: 1,
    epoch: 1,
    event_id: "wrap",
    action: HumanTakeover,
  }
  guard last.step(wrapped) is Err(problem) else { fail("sequence wrapped") }
  @test.assert_eq(problem.rule.code(), "I010")
  let checker = Checker()
  checker.state = last
  assert_false(checker.feed(b"{}"))
  guard checker.finish().diagnostic is Some(err) else {
    fail("missing diagnostic")
  }
  @test.assert_eq(err.rule.code(), "I010")
  @test.assert_eq(err.at.line, None)
}
