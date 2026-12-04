# Concepts

An example test keeps one answer. An oracle keeps the reasoning that produces every answer, and then tries hard to
prove itself wrong.

## The parts, and why they stay apart

- **Law.** One promise, written so that a reader could predict what the code should do without reading the code. It
  names its **authority** (a spec section, or a dated decision and who made it) and its **limits** (what it does not
  claim). The code's own output is evidence, never authority: if the law only restates what the code does, it can
  never catch the code.
- **History.** Everything that happens in one run: the starting conditions and a list of steps. A **grammar**
  (`history(_:)`) generates histories from a seed. A step that targets something names it by position ("finish the
  second running job", not "finish job 17"), so a history stays meaningful after steps are removed from it.
- **Model.** A small, independent computation of what should be observed after each step. It keeps its own plain
  state (arrays, sets, dictionaries) and never calls the code under test. When the model and the code agree on a bug,
  the oracle is blind to it; keeping them apart is what makes the agreement mean something.
- **Driver.** Runs each step through the real code and records what it shows, as plain data that compares, prints and
  replays the same way on every machine. It decides nothing.
- **Check.** The only place a law can fail. Compare the whole observation with the model's (`differs`), accept any of
  the answers a contract leaves open (`oneOf`), or judge a structural promise on the observation alone (`holds`).
  Judge structural laws before the model's law, so each can be shown to fail on its own.

## How an oracle earns trust

- **Reach.** Generated histories can quietly miss the hard cases. Declare the states that matter and how many histories
  per campaign must enter each one. A state the oracle reports but never declared is a failure too, so a misspelled
  name can't hide a gap.
- **Calibration.** Plant a wrong answer: bend an observation (`corrupt`), or wire the code wrongly (`mutant`). The named
  law, and no other, must reject it. A check that can't fail its own calibration proves nothing. When no history is
  given, the generated campaign itself has to find a history that exposes the plant, which also tests the grammar.
- **Shrinking.** A failing history is reduced by delta debugging: drop chunks of steps, then single steps, for as long
  as the smaller history still breaks the same law. A smaller history that fails some other way doesn't count, so the
  report keeps showing the first failure's law.
- **Replay.** Every failure carries `ORACLE_REPLAY='Name@seed:i,j,k'`: the seed that generated the history and the
  steps that survived shrinking. Set it and rerun the test to run exactly that history.
- **Determinism.** Each campaign runs a few histories twice and compares their traces. A driver that records clock
  readings or random ids instead of relations ("the same id as before") fails here.

## Working with oracles

1. Write the promise down first, with its authority and limits, and get it agreed before writing code.
2. Write the model from the promise, not from the code.
3. Observe at the moment the promise applies, as plain data.
4. Generate varied histories, and declare the states they must reach.
5. Calibrate: plant the regression you fear, and make sure the right law catches it.
6. When the oracle and the code disagree, decide which one is wrong before changing either. Keep the shrunk history
   as a `regression`.

When a bug slips past an oracle, ask why the oracle missed it. The answer is usually a missing step in the grammar, a
missing observation, or a law that judges too little, and fixing that catches the next bug of the same kind.
