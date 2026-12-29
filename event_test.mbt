///|
test "control actions are global, starts identify a task, effects identify both" {
  for
    action in [
      @agenttracecheck.HumanTakeover,
      @agenttracecheck.AutomationResumed,
    ] {
    @test.assert_eq(action.task_id(), None)
    @test.assert_eq(action.attempt_id(), None)
  }
  let start = @agenttracecheck.TaskStarted("A")
  @test.assert_eq(start.task_id(), Some("A"))
  @test.assert_eq(start.attempt_id(), None)
  let task_id = "A"
  let attempt_id = "a1"
  let effects = [
    @agenttracecheck.EffectAttempted(task_id~, attempt_id~),
    @agenttracecheck.EffectDenied(task_id~, attempt_id~),
    @agenttracecheck.EffectCommitted(task_id~, attempt_id~),
  ]
  @test.assert_eq(effects.map(a => a.type_name()), [
    "effect_attempted", "effect_denied", "effect_committed",
  ])
  for action in effects {
    @test.assert_eq(action.task_id(), Some(task_id))
    @test.assert_eq(action.attempt_id(), Some(attempt_id))
  }
}
