///|
/// A v1 event with all required fields checked by parse_event.
pub struct Event {
  seq : Int32
  event_id : String
  epoch : Int32
  action : Action
}

///|
/// Each effect carries its originating task ID and a trace-wide attempt ID.
pub(all) enum Action {
  TaskStarted(String)
  HumanTakeover
  AutomationResumed
  EffectAttempted(task_id~ : String, attempt_id~ : String)
  EffectDenied(task_id~ : String, attempt_id~ : String)
  EffectCommitted(task_id~ : String, attempt_id~ : String)
}

///|
/// Return the protocol spelling, independent of the MoonBit constructor name.
pub fn Action::type_name(self : Action) -> String {
  match self {
    TaskStarted(_) => "task_started"
    HumanTakeover => "human_takeover"
    AutomationResumed => "automation_resumed"
    EffectAttempted(..) => "effect_attempted"
    EffectDenied(..) => "effect_denied"
    EffectCommitted(..) => "effect_committed"
  }
}

///|
pub fn Action::task_id(self : Action) -> String? {
  match self {
    TaskStarted(task_id)
    | EffectAttempted(task_id~, ..)
    | EffectDenied(task_id~, ..)
    | EffectCommitted(task_id~, ..) => Some(task_id)
    HumanTakeover | AutomationResumed => None
  }
}

///|
pub fn Action::attempt_id(self : Action) -> String? {
  match self {
    EffectAttempted(attempt_id~, ..)
    | EffectDenied(attempt_id~, ..)
    | EffectCommitted(attempt_id~, ..) => Some(attempt_id)
    TaskStarted(_) | HumanTakeover | AutomationResumed => None
  }
}
