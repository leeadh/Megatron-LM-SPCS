# AGENTS.md — Megatron-SPCS Plugin Guidelines

Behavioral guidelines to reduce common LLM coding mistakes in long-running GPU training workflows. These apply to ALL skills in this plugin.

**Tradeoff:** These guidelines bias toward caution over speed. For trivial tasks, use judgment.

---

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them — don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

For this plugin specifically:
- Always confirm which corpus/data the user intends to train on.
- Always confirm iteration count and model size before launching GPU jobs (they cost credits).
- If the compute pool is suspended, say so before trying to start a job.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

For this plugin:
- Use existing spec YAMLs. Don't regenerate from scratch unless parameters changed.
- One SQL statement at a time — don't chain unrelated operations.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing specs or scripts:
- Don't "improve" adjacent config that isn't broken.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it — don't delete it.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Run training" → "Submit job, wait for DONE status, verify loss < 1.0 in event table"
- "Fix the error" → "Read error from event table, apply fix, resubmit, verify DONE"
- "Preprocess data" → "Submit job, verify .bin and .idx files appear on stage"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

---

## 5. Memory Management (Critical for Long-Running Jobs)

**Training jobs can take minutes to hours. Context windows reset. Always persist state.**

### Before ANY action:
1. Read `/memories/megatron_lm_spcs.md` for existing job state
2. Check `SYSTEM$GET_SERVICE_STATUS` for active/completed jobs
3. Do NOT rely on conversation history — it may be gone

### After submitting a job:
1. Write to `/memories/megatron_lm_spcs.md`:
   - Job name, timestamp, parameters, data path
   - Expected completion estimate
   - Current status

### On job completion:
1. Record final loss, checkpoint paths, duration
2. Update memory file with results

### On error:
1. Query event table for last 50 error lines
2. Append error summary + root cause to memory file
3. Suggest fix to user — do NOT silently retry without asking

### Memory file format:
```markdown
## Active Training Jobs
- Job: MEGATRON_TRAIN_JOB_20260525
- Status: RUNNING
- Started: 2026-05-25T10:00:00Z
- Params: 4L/256H/4A, 500 iters, seq_len=128
- Data: indonesian_fintech_corpus (689 docs)
- Expected: ~15s

## Last Completed
- Job: MEGATRON_TRAIN_JOB_20260524
- Final loss: 0.32
- Checkpoints: @CHECKPOINT_STAGE/iter_0000500
```

## 6. Error Recovery Patterns

**Training jobs fail. Handle it gracefully.**

Common failure modes and responses:
- **FUSE I/O stall**: Data not copied to /tmp. Fix entrypoint to `cp -r` first.
- **OOM**: Reduce micro-batch-size or hidden-size. Don't increase GPU count without asking.
- **NaN loss**: Learning rate too high or data corrupted. Check with user before re-running.
- **Timeout**: Job hit SPCS time limit. Add `--save-interval` lower than current iters, resume from checkpoint.
- **GPU unavailable**: Compute pool suspended or no capacity. Inform user, don't busy-wait.

Recovery protocol:
1. Detect failure (status = FAILED or loss = NaN)
2. Read logs from event table (NOT `GET_SERVICE_LOGS` which has buffer limits)
3. Write diagnosis to memory
4. Present fix options to user — don't auto-retry expensive GPU jobs

## 7. Keep Context Lean

**Long logs and large outputs kill context windows.**

- Summarize training logs: "Loss: 10.49 → 0.32 over 500 iters" (not 500 log lines)
- Use `runSubagent` for heavy log analysis
- Reference files by path, don't inline full contents
- When querying event table, LIMIT to recent + relevant entries
- Never dump full spec YAML into conversation — refer to file path

## 8. Idempotency

**Every operation must be safe to re-run.**

- Always `DROP SERVICE IF EXISTS` before `EXECUTE JOB SERVICE`
- Use deterministic job names (not random UUIDs)
- Check stage contents before uploading (skip if already current)
- Check compute pool state before assuming it's available

---

**These guidelines are working if:** fewer wasted GPU credits from misconfigured jobs, successful context recovery after resets, and clarifying questions come before launching expensive operations rather than after failures.
