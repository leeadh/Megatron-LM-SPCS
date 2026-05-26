# Training a Domain-Specific LLM on Snowflake: Building Megatron-LM on SPCS with a Cortex Code Agent

## Why I Trained a Language Model Inside a Data Warehouse

Large language models like GPT-4 and Claude are impressive generalists — but they struggle with niche domains. Ask them about Indonesian credit scoring terminology, PLN electricity token purchases, or OJK regulatory frameworks, and you'll get generic or incomplete answers.

I wanted to explore: **can you pre-train a language model directly inside Snowflake, using GPU infrastructure that sits next to your data?**

The answer is yes. Here's how I did it using NVIDIA Megatron-LM on Snowpark Container Services (SPCS), and what I learned along the way.

---

## The Use Case: Indonesian Financial Services

Indonesia has a unique financial ecosystem with terminology that global LLMs don't handle well:

- **Kolektabilitas** — a 5-tier credit classification system (Lancar, Dalam Perhatian Khusus, Kurang Lancar, Diragukan, Macet)
- **Token listrik PLN** — prepaid electricity tokens purchased via mobile apps, with denominations from Rp 20,000 to Rp 1,000,000
- **SLIK OJK** — Indonesia's credit bureau system that replaced BI Checking
- **QRIS** — Bank Indonesia's universal QR payment standard
- **Alternative credit scoring** — using PLN payment history and telco data to assess creditworthiness for the unbanked

Banks like BRI, BCA, and fintech lenders are increasingly using electricity payment patterns to predict credit default. A customer who pays their PLN token consistently for 12 months has a 40% lower probability of defaulting on a loan.

This kind of domain knowledge — the relationship between `token listrik`, `kolektabilitas`, and `skor kredit` — is exactly what a pre-trained domain model should understand natively.

---

## The Architecture

Everything runs on Snowflake. No external cloud, no data leaving the platform.

```
Local Machine                    Snowflake (SPCS)
─────────────                    ────────────────
Build Docker image    ────────>  Image Registry (MEGATRON_REPO)
Upload JSONL corpus   ────────>  @RAW_DATA_STAGE

                                 EXECUTE JOB SERVICE #1: Preprocessing
                                   JSONL → GPT-2 tokenizer → .bin/.idx

                                 EXECUTE JOB SERVICE #2: Training
                                   torchrun + Megatron pretrain_gpt.py
                                   NVIDIA A10G GPU, FP16, 500 iterations
                                   
                                 Output: Model checkpoints → @CHECKPOINT_STAGE
```

Key components:
- **NVIDIA Megatron-LM** — the same framework used to train GPT-3 scale models
- **Snowpark Container Services** — managed GPU containers inside Snowflake
- **GPU_NV_S** — NVIDIA A10G with 24GB VRAM (can scale to 8x A100 with GPU_NV_L)
- **Snowflake Stages** — object storage for training data and model checkpoints

---

## The Training Data

I created a corpus of 689 documents covering Indonesian fintech and telco:

```json
{"text": "Kredit Usaha Rakyat (KUR) adalah program pinjaman bersubsidi dari pemerintah Indonesia yang ditujukan untuk usaha mikro, kecil, dan menengah (UMKM). Plafon KUR Mikro maksimal Rp 50 juta dengan suku bunga 6 persen per tahun."}

{"text": "Token listrik PLN prabayar dapat dibeli melalui PLN Mobile ATM minimarket dan fintech. Denominasi token mulai Rp 20.000 hingga Rp 1.000.000 menghasilkan kode STS 20 digit."}

{"text": "Alternative credit scoring menggunakan data non-tradisional: riwayat pembayaran listrik PLN pembelian pulsa transaksi e-commerce untuk masyarakat unbanked."}
```

Four domains covered:
1. **Banking** — KUR, OJK, SLIK, kolektabilitas, BI-FAST, CAR, NPL
2. **PLN/Electricity** — Token listrik, KWH, tarif dasar, SPBKLU, net metering
3. **Credit Scoring** — NIK hashing, data clean rooms, alternative scoring, UU PDP
4. **Telecommunications** — Palapa Ring, 5G, e-money (GoPay, OVO, DANA), super apps

---

## The Pipeline: From Raw Text to Trained Model

### Step 1: Preprocessing

Megatron-LM can't read raw text during training — it's too slow. First, you tokenize everything into binary format:

```
"Snowflake is a cloud" → [15839, 318, 257, 6279]  (token IDs)
```

This runs as an SPCS job:
```sql
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  FROM @SPECS_STAGE SPECIFICATION_FILE = 'preprocess_spec.yaml'
```

Output: `corpus_text_document.bin` (98 KB of tokenized binary data)

### Step 2: Training

The actual GPU training — this is where the model learns:

```sql
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  FROM @SPECS_STAGE SPECIFICATION_FILE = 'training_spec.yaml'
```

Configuration:
- 4-layer GPT model (5 million parameters)
- Sequence length: 128 tokens
- Batch size: 4
- FP16 mixed precision
- Cosine learning rate decay
- 500 training iterations

---

## The Results

This is where it gets interesting. The training loss curve:

| Iteration | Loss | What It Means |
|-----------|------|---------------|
| 25 | 10.49 | Random guessing (1 in 50,000 chance of picking the right word) |
| 100 | 3.71 | Starting to learn patterns |
| 200 | 1.62 | Understanding sentence structure |
| 300 | 0.76 | Predicting Indonesian fintech terms correctly |
| 500 | 0.32 | 72% confidence on next-token prediction |

**97% reduction in loss.** The model went from random guessing to confidently predicting Indonesian fintech terminology.

Validation perplexity dropped from 22.6 to 1.29 — meaning the model is nearly certain about what comes next in sentences like "Kolektabilitas kredit dibagi menjadi **5** kategori" or "Token listrik PLN prabayar dapat dibeli melalui **PLN Mobile**."

Total training time: **15 seconds** on a single A10G GPU.

---

## Why Not Just Fine-Tune GPT-4?

Fair question. For 99% of use cases, you should use RAG or fine-tuning on an existing model. But pre-training has specific advantages:

| Consideration | API-based LLM | Pre-trained on SPCS |
|---|---|---|
| Data leaves your environment | Yes (sent to OpenAI/Anthropic) | No (stays in Snowflake) |
| Per-token cost for batch processing | $$ per million tokens | Zero after training |
| Regulatory compliance (OJK, UU PDP) | May not comply | Full compliance |
| Customization depth | Surface-level | Fundamental understanding |
| Processing 10M credit applications | Slow, expensive | Fast, local |

For Indonesian banks processing millions of applications with proprietary terminology, having a model that *natively thinks* in Indonesian fintech — rather than translating from English — is a meaningful advantage.

---

## What I Learned

1. **SPCS works for GPU training.** The infrastructure handles container orchestration, stage mounting, and GPU allocation seamlessly.

2. **Data preparation matters more than model size.** 689 well-crafted documents produced better loss curves than random data ever could, even with a tiny 5M parameter model.

3. **The NGC base image is too big for Docker Desktop.** The 15GB NVIDIA PyTorch container crashed Docker on my Mac. The standard `pytorch/pytorch` image (6GB) works fine and includes everything needed.

4. **Megatron-LM has evolved.** The latest version requires Transformer Engine and Apex for default operation. Use `--transformer-impl local --no-persist-layer-norm --no-gradient-accumulation-fusion` to run without them.

5. **Stage FUSE mounts are slow for random I/O.** Copy data to local disk (`/tmp`) inside the container before training. The FUSE mount is fine for sequential reads but Megatron's dataset index builder does random access.

---

## Scaling This Up

What we built is a proof of concept. Here's what a production deployment looks like:

| Scale | GPU | Model | Data | Time |
|-------|-----|-------|------|------|
| POC (this) | 1x A10G | 5M params | 147 KB | 15 seconds |
| Medium | 4x A10G | 350M params | 10 GB | Hours |
| Large | 8x A100 | 1.5B params | 100 GB | Days |
| Enterprise | 8x H100 | 7B+ params | 1 TB+ | Weeks |

Snowflake offers GPU_NV_L (8x A100, 320GB VRAM) and GPU_NV_XL (8x H100, 640GB VRAM) for serious training workloads. Megatron-LM's tensor and pipeline parallelism scale efficiently across all 8 GPUs on a single node.

---

## The Code

Everything is open and reproducible:

```
Megatron-LM-SPCS/
├── docker/Dockerfile              # PyTorch + Megatron-LM
├── data/indonesian_fintech_corpus.jsonl  # Training corpus
├── specs/training_spec.yaml       # SPCS job specification
├── specs/preprocess_spec.yaml     # Tokenization job spec
└── sql/01-05_*.sql               # Snowflake setup scripts
```

The entire pipeline — from `CREATE COMPUTE POOL` to seeing training loss decrease — can be reproduced in under 30 minutes.

---

## Developer Experience: The CoCo Plugin

Running a GPU training pipeline on Snowflake involves many moving parts: compute pools, image registries, YAML specs, stage mounts, tokenizer dependencies, FUSE quirks, checkpoint management. Remembering the exact sequence of SQL commands and flags is unrealistic — especially when a training job errors out at iteration 400 and you need to resume.

We solved this by packaging the entire workflow as a **Cortex Code (CoCo) plugin** — a set of skills that the AI coding agent can invoke conversationally.

### What is a CoCo Plugin?

Cortex Code is Snowflake's AI-powered IDE. Plugins extend it with domain-specific skills — structured instructions that teach the agent *how* to perform complex multi-step tasks. Instead of copy-pasting SQL from documentation, you type a natural language command and the agent executes the full workflow.

Our plugin is called `/megatron-spcs` and provides three skills:

### Skill 1: `/megatron-spcs:preprocess`

**What it does logically:**
1. Checks that raw JSONL data exists on `@RAW_DATA_STAGE`
2. Clears any stale processed data from previous runs
3. Submits an SPCS job that runs Megatron's `preprocess_data.py` inside the GPU container
4. The job tokenizes each document using GPT-2 BPE, assigns token IDs, and writes compact binary files (`.bin` for token sequences, `.idx` for document boundaries)
5. Verifies output files landed on `@PROCESSED_DATA_STAGE`

**Why binary format?** Megatron needs random access to documents during training. JSONL requires parsing text on every read. Binary format lets the data loader seek directly to any document by offset — critical for shuffling across thousands of epochs.

```
/megatron-spcs:preprocess
> Tokenizing 689 documents from @RAW_DATA_STAGE/indonesian_fintech_corpus.jsonl
> Job submitted: MEGATRON_PREPROCESS_JOB
> Output: @PROCESSED_DATA_STAGE/corpus_text_document.{bin,idx}
```

### Skill 2: `/megatron-spcs:train`

**What it does logically:**
1. Reads `/memories/megatron_lm_spcs.md` for any prior job state (supports resume after context resets)
2. Verifies infrastructure: compute pool active, processed data exists, vocab files present
3. Drops any existing job with the same name (idempotent re-runs)
4. Submits `EXECUTE JOB SERVICE` with the training spec — which internally:
   - Copies data from FUSE-mounted stage to local `/tmp` (avoids slow random I/O on FUSE)
   - Launches `torchrun` with Megatron's `pretrain_gpt.py`
   - Runs the full training loop: forward pass → cross-entropy loss → backward pass → Adam optimizer step
   - Saves checkpoints at configured intervals to `/tmp`, then copies back to `@CHECKPOINT_STAGE`
5. Writes job name, parameters, and timestamp to persistent memory
6. Returns immediately — doesn't block waiting for GPU completion

```
/megatron-spcs:train
> Training 4-layer GPT on corpus_text_document for 500 iterations...
> Job submitted: MEGATRON_TRAIN_JOB
> Params: 4L/256H/4A, seq_len=128, lr=6e-4, fp16
> Monitor with: /megatron-spcs:monitor
```

### Skill 3: `/megatron-spcs:monitor`

**What it does logically:**
1. Checks `SYSTEM$GET_SERVICE_STATUS` for current job state (PENDING/READY/DONE/FAILED)
2. Queries the Snowflake event table for training logs — specifically lines containing `lm loss`
3. Extracts loss values, learning rate, and iteration count from structured log output
4. Summarizes progress concisely (doesn't dump raw logs into the conversation)
5. Lists saved checkpoints on `@CHECKPOINT_STAGE`
6. If job failed: extracts error lines from event table and suggests a fix
7. Updates `/memories/megatron_lm_spcs.md` with current status

```
/megatron-spcs:monitor
> Job: MEGATRON_TRAIN_JOB | Status: DONE
> Loss curve: 10.49 → 3.71 → 1.10 → 0.32 (500 iters)
> Checkpoints: iter_0000250, iter_0000500 on @CHECKPOINT_STAGE
> Final perplexity: 1.29
```

### Plugin Architecture

```
.cortex/plugins/megatron-spcs/
├── .cortex-plugin/
│   └── plugin.json              # Manifest: name, version, points to AGENTS.md
├── AGENTS.md                    # Behavioral guidelines for the AI agent
└── skills/
    ├── train/SKILL.md           # Full training workflow + SQL + verification steps
    ├── preprocess/SKILL.md      # Preprocessing workflow + input/output specs
    └── monitor/SKILL.md         # Monitoring queries + expected metrics table
```

Each `SKILL.md` has two parts:

**Frontmatter** — YAML metadata with trigger phrases that activate the skill:
```yaml
---
name: train
description: "Launch Megatron-LM GPT pre-training on SPCS."
triggers: train megatron, run training, launch training job, pretrain model
---
```

**Body** — Step-by-step instructions with SQL templates, verification checks, and expected outputs. The agent follows these like a runbook, but can adapt when things go wrong.

### Memory Management: Surviving Context Resets

LLM agents have finite context windows. A training job that takes 15 minutes (or 15 hours for production models) will outlive any single conversation. We handle this with a **mandatory memory protocol** baked into every skill:

1. **Before acting**: Read `/memories/megatron_lm_spcs.md` for prior state
2. **After submitting**: Write job ID, parameters, and expected duration to memory
3. **On completion**: Record final loss, checkpoint paths, duration
4. **On failure**: Write error diagnosis so the next session can pick up where this one left off

> **Note:** `/memories/` is the virtual path used by CoCo's built-in `memory` tool. On disk, it maps to `~/.snowflake/cortex/memory/`. Users don't interact with it directly — the agent reads and writes it automatically via the tool API.

This means you can close your laptop, come back tomorrow, type `/megatron-spcs:monitor`, and the agent knows exactly which job to check — even though the original conversation is gone.

### AGENTS.md: Teaching the Agent Good Habits

GPU jobs cost real money. An agent that auto-retries a misconfigured training run wastes credits. Our `AGENTS.md` encodes behavioral guidelines (inspired by [Andrej Karpathy's coding principles](https://github.com/forrestchang/andrej-karpathy-skills)):

- **Think before launching** — confirm model size, iteration count, and data path with the user before submitting GPU jobs
- **Simplicity first** — use existing spec files; don't regenerate YAML from scratch
- **Surgical changes** — only modify parameters the user asked to change
- **Goal-driven execution** — every step has a verification check (job status, file on stage, loss value)
- **Never auto-retry expensive operations** — if training fails, diagnose and ask before resubmitting
- **Keep context lean** — summarize 500 log lines into one sentence; use subagents for heavy analysis

---

## Conclusion

Pre-training a language model inside Snowflake is now practical. SPCS provides the GPU infrastructure, Megatron-LM provides the training framework, and your data never leaves the platform.

For Indonesian financial institutions navigating OJK regulations and UU PDP data protection requirements, this means they can build AI that deeply understands their domain — kolektabilitas, token listrik, skor kredit, and all — without sending a single byte to an external API.

The model we trained is tiny and the corpus is small. But the loss curve tells the story: given real domain data and enough compute, this approach produces models that genuinely understand specialized terminology that global LLMs miss.

---

*Built on: Snowflake SPCS, NVIDIA A10G GPU, Megatron-LM, PyTorch 2.2, CUDA 12.1*

*Account: SFSENORTHAMERICA-ADRIANUSWEST | Compute Pool: MEGATRON_GPU_POOL (GPU_NV_S)*
