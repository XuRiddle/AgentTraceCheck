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
