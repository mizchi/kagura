///|
/// Semantic actions are independent of pixels, input devices and presentation.
#derive(Eq)
pub(all) enum AgentAction {
  Begin
  ChooseCharacter(CharacterId)
  PlayCard(Int32, Int32)
  UsePotion(Int32, Int32)
  EndTurn
  ContinueBattle
  ChooseReward(Int32)
  SkipReward
  Rest
  Explore(RunChoiceAction)
}

///|
pub struct AgentChoice {
  id : String
  label : String
  action : AgentAction
}

///|
#derive(Debug, Eq)
pub(all) enum AgentStepResult {
  Applied
  StaleRevision
  IllegalChoice
  Terminal
}

///|
/// Only this owner can mutate a run. Observations and choices are detached values.
struct AgentSession {
  scene : @scene_flow.SceneState[AppScene]
  seed : Int32
  mut run : RunState?
  mut revision : Int32
}

///|
pub extend AgentAction with Eq::{equal, not_equal}

///|
pub extend AgentStepResult with Eq::{equal, not_equal}

///|
pub extend AgentStepResult with @moonbitlang/core/debug.Debug::{to_repr}
