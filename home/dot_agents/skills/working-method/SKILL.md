---
name: working-method
description: Rules for starting unfamiliar or hard-to-reverse work, verifying against a reference, and running work in parallel. Use before starting such work, when asked to confirm something against a source, or before fanning out parallel agents.
---

# Working method

Apply these only where they pay off. Each rule says when to skip it.

## 1. Before starting something unfamiliar

Write three things down first. If you cannot, it is not time to start.

```
Done:     what to check to call it a success
Abandon:  what state means stop
By when:  the date after which you stop
```

All three are required. An abandon condition without a date never fires.
Check the hardest part first. In an unfamiliar domain, deciding the criterion is often the hardest part;
pipelines, tools, and automation are scaffolding.

Why: the cost is rarely in abandoning, it is in abandoning late.
Skip when: undoing is cheaper than setting criteria (one file edit you can revert). Apply only to
hard-to-reverse work.

## 2. When verifying against a reference

A citation is not enough. State the condition under which this check would be invalid.

```
Checked:  what was checked and how
Source:   where
Invalid if: what would have to be true for this to be wrong
```

Why: a check can be real (command run, source cited) and still wrong when the environment already had the
setting being tested. If you cannot rule that out, leave it as unverified.
Skip when: a wrong check costs nothing.

## 3. Before running in parallel

Run the pipeline sequentially once, end to end, and only then in parallel. If its shape changes, run it
sequentially once more. What gets validated is the shape, not the task.

Why: a loose pipeline run in parallel produces junk in bulk.
Skip when: one sequential run costs more than a failed parallel run, and a wrong result can be discarded.

## When you stop

Leave two lines:

```
Abandoned: what
Criteria:  written before starting? yes/no (and the criteria if yes)
```

Whether the criteria were written decides the fix: bad criteria need better criteria; no criteria need
discipline. The cost alone cannot tell the two apart.
