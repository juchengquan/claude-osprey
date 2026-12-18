# Builds in two phases, and splits

**An issue with open forks** (its text says "to decide", or investigation could change the plan) is
built in two phases: the builder investigates and STOPS with a report and the forks, each with a
recommendation; the owner decides (ask at most four questions at once); the decisions are recorded
as a comment on the issue; then the build goes on.

**An issue that needs what the hard rules do not allow** (a new call to a live service, a new
command against live state) is built rules first, in two phases: the builder investigates against a
private copy, never the live one, and STOPS with the exact calls it needs; this session opens a
docs-only PR amending the *hard rules* setting with them; the owner merges it; then the build goes
on under the amended rules.

**An issue too big for one PR** is not split on the fly: propose breaking it into tickets (the
`to-tickets` skill, then `implement-spec` to build them, where installed), or else put the split to
the owner as a fork.
