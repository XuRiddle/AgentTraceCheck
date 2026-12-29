///|
priv enum Outcome {
  Pending
  Denied(Int32)
  Committed(Int32)
}

///|
priv struct Attempt {
  opened : Event
  outcome : Outcome
}

///|
/// Only called after verifying the sequence, task and original grant.
fn State::record_effect(
  self : State,
  event : Event,
  task : Task,
  task_id : String,
  attempt_id : String,
) -> Result[State, Diagnostic] {
  let prior = self.attempts.get(attempt_id)
  if event.action is EffectAttempted(..) {
    if prior is Some(previous) {
      return Err(
        event
        .location(event.seq)
        .issue(
          DuplicateAttempt,
          "attempt_id already used",
          related_line=previous.opened.seq,
        ),
      )
    }
    let opened : Attempt = { opened: event, outcome: Pending, }
    return Ok({ ..self, attempts: self.attempts.insert(attempt_id, opened), })
  }
  let at = event.location(event.seq)
  guard prior is Some(attempt) else {
    return Err(
      at.issue(UnknownAttempt, "outcome without a matching effect_attempted"),
    )
  }
  if attempt.opened.action.task_id() != Some(task_id) {
    return Err(
      at.issue(
        WrongOwner,
        "attempt belongs to another task",
        related_line=attempt.opened.seq,
      ),
    )
  }
  match attempt.outcome {
    Pending => ()
    Denied(line) if event.action is EffectCommitted(..) =>
      return Err(
        at.issue(
          CommitAfterDenial,
          "denied attempt later committed",
          related_line=line,
        ),
      )
    Denied(line) | Committed(line) =>
      return Err(
        at.issue(
          AttemptClosed,
          "attempt already has a terminal outcome",
          related_line=line,
        ),
      )
  }
  if event.action is EffectCommitted(..) {
    let closed = { ..attempt, outcome: Committed(event.seq), }
    let updated = { ..task, committed_at: Some(event.seq), }
    Ok({
      ..self,
      attempts: self.attempts.insert(attempt_id, closed),
      tasks: self.tasks.insert(task_id, updated),
      committed: self.committed + 1,
    })
  } else {
    let closed = { ..attempt, outcome: Denied(event.seq), }
    Ok({
      ..self,
      attempts: self.attempts.insert(attempt_id, closed),
      denied: self.denied + 1,
    })
  }
}

///|
/// Call at EOF only. The first *unresolved* opening in physical order is the
/// witness, regardless of the iteration order of the persistent hash map.
pub fn State::check_end(self : State) -> Diagnostic? {
  if self.accepted_events() == 0 {
    return Some(location().issue(EmptyTrace, "empty trace"))
  }
  if self.attempts.length() == self.committed + self.denied {
    return None
  }
  let mut first : Event? = None
  for _, attempt in self.attempts {
    if attempt.outcome is Pending {
      match first {
        Some(earlier) if earlier.seq < attempt.opened.seq => ()
        _ => first = Some(attempt.opened)
      }
    }
  }
  first.map(event => {
    event
    .location(event.seq)
    .issue(
      PendingAttempt,
      "end of trace before this attempt was denied or committed",
    )
  })
}
