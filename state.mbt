///|
pub(all) enum Mode {
  Automatic
  Manual
}

///|
priv struct Task {
  epoch : Int32
  started_at : Int32
  committed_at : Int32?
}

///|
/// Persistent maps let callers replay alternative suffixes from a prefix.
/// There is no mutable authority shared between runs.
pub struct State {
  mode : Mode
  epoch : Int32
  committed : Int32
  denied : Int32
  priv last_seq : Int32
  priv events : @hashmap.HashMap[String, Int32]
  priv tasks : @hashmap.HashMap[String, Task]
  priv attempts : @hashmap.HashMap[String, Attempt]
}

///|
pub fn State::initial() -> State {
  {
    mode: Automatic,
    epoch: 1,
    committed: 0,
    denied: 0,
    last_seq: 0,
    events: @hashmap.empty(),
    tasks: @hashmap.empty(),
    attempts: @hashmap.empty(),
  }
}

///|
pub fn State::accepted_events(self : State) -> Int32 {
  // Persistent HashMap.length traverses the map. Contiguous sequence numbers
  // already give the exact count of accepted rows in constant time.
  self.last_seq
}

///|
fn Event::location(self : Event, line : Int32) -> Location {
  {
    line: Some(line),
    seq: Some(self.seq),
    event_id: Some(self.event_id),
    event_type: Some(self.action.type_name()),
    epoch: Some(self.epoch),
    task_id: self.action.task_id(),
    attempt_id: self.action.attempt_id(),
  }
}

///|
/// Validate in arrival order. A failure leaves the caller's prefix unchanged.
pub fn State::step(self : State, event : Event) -> Result[State, Diagnostic] {
  if self.accepted_events() == 2147483647 {
    return Err(location().issue(Sequence, "trace exceeds v1 sequence range"))
  }
  let line = self.accepted_events() + 1
  let at = event.location(line)
  if event.seq != line {
    return Err(at.issue(Sequence, "expected seq \{line}, got \{event.seq}"))
  }
  if self.events.get(event.event_id) is Some(first) {
    return Err(
      at.issue(DuplicateEvent, "event_id already used", related_line=first),
    )
  }
  let next = match event.action {
    HumanTakeover | AutomationResumed => {
      let mode = match (self.mode, event.action) {
        (Automatic, HumanTakeover) => Manual
        (Manual, AutomationResumed) => Automatic
        _ =>
          return Err(
            at.issue(
              InvalidTransition,
              "takeover and resume must alternate, starting with takeover",
            ),
          )
      }
      if self.epoch == 2147483647 {
        return Err(
          at.issue(WrongEpoch, "no further v1 authority epoch is available"),
        )
      }
      let expected = self.epoch + 1
      if event.epoch != expected {
        return Err(
          at.issue(WrongEpoch, "authority change requires epoch \{expected}"),
        )
      }
      { ..self, mode, epoch: expected, }
    }
    TaskStarted(task_id) => {
      if self.mode is Manual {
        return Err(
          at.issue(
            InvalidTransition,
            "cannot start an automated task during human control",
          ),
        )
      }
      if self.tasks.get(task_id) is Some(task) {
        return Err(
          at.issue(
            DuplicateTask,
            "task_id cannot acquire a new grant",
            related_line=task.started_at,
          ),
        )
      }
      if event.epoch != self.epoch {
        return Err(
          at.issue(WrongEpoch, "new task requires current epoch \{self.epoch}"),
        )
      }
      let task = { epoch: self.epoch, started_at: line, committed_at: None, }
      { ..self, tasks: self.tasks.insert(task_id, task), }
    }
    EffectAttempted(task_id~, attempt_id~)
    | EffectDenied(task_id~, attempt_id~)
    | EffectCommitted(task_id~, attempt_id~) => {
      guard self.tasks.get(task_id) is Some(task) else {
        return Err(at.issue(UnknownTask, "no task_started for this task_id"))
      }
      // Check the original grant at commit time. A fresh-looking epoch in a
      // later event cannot restore a revoked task or hide a known violation.
      if event.action is EffectCommitted(..) {
        if self.mode is Manual {
          return Err(
            at.issue(
              ManualCommit,
              "effect committed during human control",
              related_line=task.started_at,
            ),
          )
        }
        if task.epoch != self.epoch {
          return Err(
            at.issue(
              StaleCommit,
              "task grant at epoch \{task.epoch} expired, current epoch is \{self.epoch}",
              related_line=task.started_at,
            ),
          )
        }
        if task.committed_at is Some(first) {
          return Err(
            at.issue(
              DuplicateCommit,
              "task already committed an effect",
              related_line=first,
            ),
          )
        }
      }
      if event.epoch != task.epoch {
        return Err(
          at.issue(
            WrongEpoch,
            "effect must carry original task epoch \{task.epoch}",
            related_line=task.started_at,
          ),
        )
      }
      match self.record_effect(event, task, task_id, attempt_id) {
        Ok(updated) => updated
        Err(issue) => return Err(issue)
      }
    }
  }
  Ok({
    ..next,
    last_seq: line,
    events: self.events.insert(event.event_id, line),
  })
}
