---
title: "Machine learning and inference: from training to shipping"
topic: "engineering/ai/ml-and-inference"
scope: "Evaluation, training, acceleration, model export, serving and on-device inference for real applications"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://scikit-learn.org/stable/user_guide.html
  - https://pytorch.org/docs/stable/index.html
  - https://jax.readthedocs.io/en/latest/
  - https://onnx.ai/onnx/
  - https://onnxruntime.ai/docs/
  - https://docs.nvidia.com/cuda/
  - https://rocm.docs.amd.com/en/latest/
related:
  - references/engineering/databases/data-engineering.md
  - references/engineering/performance/performance.md
  - references/engineering/security/quality-security.md
  - references/languages/python/python.md
---

# Machine learning and inference

Most failed ML projects are not failures of model architecture. They are
failures of problem framing, evaluation, data leakage, or the gap between a
notebook and a service that must answer in 20 ms on a machine without a GPU.
This page covers the decisions from "is ML appropriate" through training,
export, serving and on-device integration, with the measurements that keep the
answers honest.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Decide what you actually need](#decide-what-you-actually-need)
- [Evaluation before modelling](#evaluation-before-modelling)
- [Classical machine learning](#classical-machine-learning)
- [Deep learning](#deep-learning)
- [Hardware acceleration](#hardware-acceleration)
- [Export and optimisation](#export-and-optimisation)
- [Serving models](#serving-models)
- [Embeddings, vector search and RAG](#embeddings-vector-search-and-rag)
- [Fine-tuning versus RAG versus prompting](#fine-tuning-versus-rag-versus-prompting)
- [On-device inference](#on-device-inference)
- [LLM application safety](#llm-application-safety)
- [A worked inference service](#a-worked-inference-service)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Deciding whether a problem needs a model, a heuristic or a hosted LLM.
- Designing an evaluation that will predict production behaviour.
- Training or fine-tuning a model and needing it to run without a Python
  notebook.
- Exporting to ONNX, TensorRT or a mobile runtime and getting different outputs.
- Shipping a model inside a Linux or Windows desktop application.
- Adding retrieval or an LLM feature and needing to bound cost, latency and
  prompt injection.

Data pipelines and feature storage are in
`references/engineering/databases/data-engineering.md`; profiling and latency measurement in
`references/engineering/performance/performance.md`.

## Decide what you actually need

| Need | First choice | When a model is justified |
| --- | --- | --- |
| Business rules with a few thresholds | Deterministic code | The rules are unknown, unstable or too numerous to maintain |
| Ranking or scoring with labelled history | Gradient-boosted trees / logistic regression | You have enough labelled examples and a baseline to beat |
| Perception (image, audio, text) | Pretrained model, fine-tuned if needed | Off-the-shelf accuracy is insufficient for the task |
| Text generation or summarisation | Hosted or local LLM | The task tolerates probabilistic output and you can evaluate it |
| Anomaly detection | Statistical baseline, then isolation forest/autoencoder | The baseline has unacceptable false positives |
| Recommendation | Popularity baseline, then collaborative filtering | Personalisation measurably improves the metric |

Always build the non-ML baseline. A rules baseline, a popularity baseline or a
"return the last value" baseline tells you whether the model earns its
complexity. If the model cannot beat the baseline on a held-out set, it is not
ready.

## Evaluation before modelling

Evaluation is the part that decides whether the rest matters.

**Splits.**

- Train/validation/test, with the test set touched once per decision, not once
  per experiment.
- Split by the unit that will be predicted in production: by user, by session,
  by device, by time. Random row splits leak when rows from the same user appear
  in both sets.
- Time-series data needs a chronological split and a rolling-origin evaluation,
  not a random split.
- Duplicates must be removed before splitting, or the model memorises them.

**Leakage.** The most common causes:

| Leakage | Example | Detection |
| --- | --- | --- |
| Target leakage | A feature computed after the outcome | Feature availability time audit |
| Train/test contamination | Same entity in both splits | Group-aware split |
| Preprocessing leakage | Scaling fitted on all data | Fit on train only, inside a pipeline |
| Temporal leakage | Using future data to predict the past | Time-based split, feature timestamps |
| Label leakage through IDs | Customer ID correlates with label | Drop IDs or hash them |

**Metrics.**

| Task | Default metric | When to add |
| --- | --- | --- |
| Binary classification, balanced | Accuracy | Precision/recall if errors differ in cost |
| Binary classification, imbalanced | PR-AUC, precision at a fixed recall | Calibration (Brier score, reliability curve) |
| Multi-class | Macro-F1, per-class recall | Confusion matrix by segment |
| Ranking | NDCG@k, MAP@k | Recall@k for candidate generation |
| Regression | MAE / RMSE | Quantile loss if tails matter |
| Probability output | Log loss, calibration | Decision threshold analysis |
| Generation | Task-specific rubric + human review | Faithfulness and citation checks |

Report metrics with confidence intervals, on slices (new users, rare classes,
regions), and against the baseline. An aggregate score hides the segment where
the model fails.

## Classical machine learning

For tabular data, gradient-boosted trees and regularised linear models are
strong defaults. They train quickly, are interpretable enough to debug, and
often beat neural networks on small datasets.

```python
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.metrics import average_precision_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler
from sklearn.ensemble import HistGradientBoostingClassifier

df = pd.read_parquet("features.parquet")
X = df.drop(columns=["label", "user_id", "event_time"])
y = df["label"]

X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)

numeric = X_train.select_dtypes("number").columns
categorical = X_train.select_dtypes(include=["object", "category"]).columns

pre = ColumnTransformer([
    ("num", Pipeline([("imp", SimpleImputer(strategy="median")),
                      ("scale", StandardScaler())]), numeric),
    ("cat", OneHotEncoder(handle_unknown="ignore", min_frequency=20), categorical),
])

model = Pipeline([
    ("pre", pre),
    ("clf", HistGradientBoostingClassifier(max_iter=300, random_state=42)),
])
model.fit(X_train, y_train)

scores = model.predict_proba(X_test)[:, 1]
print("PR-AUC:", average_precision_score(y_test, scores))
```

Fit preprocessing inside the pipeline so cross-validation refits it per fold.
An imputer or scaler fitted before the split leaks test statistics.

## Deep learning

Deep learning is appropriate when the input is unstructured (images, audio,
text) or when a large dataset makes representation learning worthwhile. It is
usually the wrong first choice for a small tabular problem.

| Framework | Model | Reason to choose it | Cost |
| --- | --- | --- | --- |
| PyTorch | Define-by-run, Pythonic | Debugging, ecosystem, research-to-production path | Packaging and version pinning |
| TensorFlow / Keras | Graph/compiled, Keras API | Deployment tooling, mobile/web runtimes, existing estates | Two APIs and a heavier graph model |
| JAX | Functional transforms, JIT | Custom training loops, compilation, accelerator research | Smaller ecosystem; functional constraints |

Core training loop in PyTorch:

```python
import torch
from torch import nn

device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
model = MyModel().to(device)
opt = torch.optim.AdamW(model.parameters(), lr=3e-4, weight_decay=0.01)
loss_fn = nn.CrossEntropyLoss()
scaler = torch.amp.GradScaler("cuda", enabled=(device.type == "cuda"))

for epoch in range(num_epochs):
    model.train()
    for x, y in train_loader:
        x = x.to(device, non_blocking=True)
        y = y.to(device, non_blocking=True)

        opt.zero_grad(set_to_none=True)
        with torch.autocast(device_type=device.type,
                            dtype=torch.float16,
                            enabled=(device.type == "cuda")):
            logits = model(x)
            loss = loss_fn(logits, y)

        scaler.scale(loss).backward()
        scaler.step(opt)
        scaler.update()

    model.eval()
    with torch.inference_mode():
        validate(model, val_loader, device)
```

Framework differences matter less than these rules:

- **Overfit a tiny batch first.** If the model cannot memorise ten examples,
  the bug is in the data pipeline, loss or labels — not the architecture.
- **Watch learning rate and batch size together.** Doubling the batch without
  adjusting the learning rate changes the effective step size.
- **Monitor train and validation loss separately.** Divergence is overfitting;
  both flat is underfitting or a broken gradient.
- **Seed and record.** `torch.manual_seed`, deterministic algorithms where
  available, and the exact package versions. Full determinism may cost
  performance and is not possible for every kernel.
- **Mixed precision needs a scaler** for FP16; BF16 on supported hardware is
  more forgiving. Validate that the loss is not NaN after the first steps.
- **Checkpoint the optimizer, not just the weights**, if training must resume.
  Store the epoch, scheduler state and RNG state.

## Hardware acceleration

| Backend | Hardware | Check | Notes |
| --- | --- | --- | --- |
| CUDA | NVIDIA GPUs | `nvidia-smi`, `nvcc --version` | Compute capability limits supported kernels and libraries |
| ROCm | AMD GPUs (supported list) | `rocm-smi`, `hipcc --version` | Framework wheels must match the ROCm version |
| MPS | Apple Silicon | `torch.backends.mps.is_available()` | Some ops are unsupported; the CPU fallback is opt-in |
| oneAPI / SYCL | Intel GPUs | `sycl-ls` | Framework support varies |
| Vulkan compute | Cross-vendor | `vulkaninfo` | Mostly via frameworks/libraries; not a general PyTorch backend |
| CPU | Everywhere | `lscpu`, `torch.get_num_threads()` | Vectorised BLAS; memory bandwidth-bound |

Rules:

- The GPU is only faster if the data pipeline can feed it. Measure GPU
  utilisation; a starved GPU at 20% is a data-loader problem.
- GPU memory is the constraint for batch size. Activation memory grows with
  batch, sequence length and model width; gradient accumulation trades time for
  memory.
- CPU inference is often the right answer for small models, low request rates or
  desktop apps. A 5 ms CPU model beats a 200 ms GPU round trip.
- Pin versions of CUDA/cuDNN/PyTorch together; a mismatch produces import errors
  or silent numerical differences.
- Containers need the GPU runtime (`--gpus all` with the NVIDIA container
  toolkit); the host driver must be compatible.

## Export and optimisation

Training frameworks are not deployment runtimes. Export to a stable format and
validate the exported model against the original.

```python
import torch

model.eval()
dummy = torch.randn(1, 3, 224, 224, device=device)
torch.onnx.export(
    model,
    dummy,
    "model.onnx",
    input_names=["input"],
    output_names=["logits"],
    dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
    opset_version=18,
)
```

Then compare outputs:

```python
import numpy as np, onnxruntime as ort, torch

with torch.inference_mode():
    ref = model(dummy).cpu().numpy()

sess = ort.InferenceSession("model.onnx", providers=["CPUExecutionProvider"])
got = sess.run(None, {"input": dummy.cpu().numpy()})[0]
np.testing.assert_allclose(ref, got, rtol=1e-4, atol=1e-5)
```

Optimisation ladder:

| Technique | What it does | Cost |
| --- | --- | --- |
| Graph fusion | Merges ops, removes copies | Runtime-dependent; validate numerics |
| Dynamic quantization | Int8 weights, dynamic activations | Small accuracy risk; CPU speedup |
| Static quantization | Calibrated activation ranges | Needs representative data |
| Quantization-aware training | Simulates quantization during training | Training effort, best accuracy |
| Pruning / distillation | Smaller student model | Retraining and evaluation |
| TensorRT / OpenVINO | Vendor graph compilers | Engine tied to GPU/driver/version; build on target |
| Batching | Amortises kernel launches | Latency vs throughput trade |

TensorRT engines are not portable across GPU architectures, drivers or TensorRT
versions. Build them in the deployment environment, keep the build step in CI,
and fail loudly when the engine cannot be deserialised.

## Serving models

Two different problems hide under "serve a model":

- **Online, low latency:** one request at a time, p95 latency matters, batching
  must not add delay. Use dynamic batching with a short window and a maximum
  batch size.
- **Offline, high throughput:** batch jobs, throughput matters, latency does
  not. Use large batches, multiple workers, and checkpointing.

Serving checklist:

- **Version everything:** model artifact hash, preprocessing code version,
  feature definitions, runtime and driver. A prediction without provenance is
  not reproducible.
- **Validate inputs** at the boundary: shape, dtype, range, encoding. A model
  that receives a string where it expects a float should return 400, not crash
  a worker.
- **Warm up** after loading: the first inference compiles kernels and allocates
  memory. Readiness should fail until warmup completes.
- **Bound concurrency and queue length.** Unbounded queues turn latency into
  memory. Return 503 when saturated.
- **Measure p50/p95/p99** and the queue wait separately from compute time.
- **Monitor drift and performance:** input distribution, prediction
  distribution, error rate by segment, latency. Labels may arrive late; use
  proxy signals until they do.
- **Roll out with shadow or canary traffic**, compare against the current model
  on the same inputs, then shift traffic.
- **Keep a fallback:** a previous model version or a non-ML baseline that can
  serve when the new one fails.

## Embeddings, vector search and RAG

Embeddings map text, images or audio into vectors whose distance approximates
semantic similarity. Vector search finds nearest neighbours; RAG uses the
retrieved text as context for a generative model.

| Component | Decision | Failure if wrong |
| --- | --- | --- |
| Embedding model | Domain, language, dimension, licence, max tokens | Poor retrieval that no prompt can fix |
| Chunking | By structure (headings, sections), 200–800 tokens with overlap | Context split mid-sentence or too coarse |
| Index | HNSW (fast, memory-heavy) or IVF-PQ (compact, approximate) | Recall too low or memory too high |
| Filtering | Metadata filters before/with ANN search | Irrelevant or unauthorised documents retrieved |
| Hybrid search | BM25 + dense, fused by rank | Exact identifiers and names missed by embeddings |
| Reranking | Cross-encoder on top-k | Good recall, poor precision in the prompt |
| Evaluation | Recall@k and MRR for retrieval; faithfulness for generation | You tune the prompt when retrieval is broken |

Rules:

- The embedding model version is part of the index. Changing it requires
  re-embedding the corpus; mixed vectors are meaningless.
- Store the source text and metadata alongside the vector so answers can cite
  and permissions can be enforced.
- Enforce document-level authorization at retrieval time; a vector search that
  ignores ACLs leaks data.
- Deduplicate near-identical chunks; they crowd the context window.
- Measure retrieval separately from generation. If the right document is not in
  the top-k, no prompt will reliably recover it.

## Fine-tuning versus RAG versus prompting

| Approach | Best for | Cost | Risk |
| --- | --- | --- | --- |
| Prompt + few-shot examples | Format, tone, simple task adaptation | Low | Brittle; token cost per call |
| RAG | Knowledge that changes, citations, private corpus | Medium | Retrieval quality; prompt injection via documents |
| Fine-tuning | Stable behaviour, style, classification, smaller model | High (data, training, eval) | Overfitting, catastrophic forgetting, stale knowledge |
| Distillation | Cost/latency reduction from a larger model | High | Quality loss on rare inputs |
| Tool calling / agents | Actions, live data, computation | Medium | Authorization, injection, runaway cost |

Fine-tuning does not reliably add facts; it shapes behaviour. If the requirement
is "knows our current prices", retrieve them.

## On-device inference

Shipping a model inside a desktop or mobile application changes the constraints:

| Constraint | Consequence |
| --- | --- |
| No network | Weights must be bundled or downloaded with integrity checks |
| Limited RAM/VRAM | Quantise, cap context, unload when idle |
| CPU diversity | Test on CPUs without AVX-512; runtime dispatch differs |
| Startup time | Lazy-load the model; do not block first paint |
| Licensing | Model and dataset licences must permit redistribution |
| Privacy | Data stays local — a feature, but logs must not leak it |
| Updates | Model updates need the same signing and rollback as code |

Patterns:

- **Process isolation.** Run inference in a child process with a memory cap and a
  timeout. A model crash then restarts the worker, not the UI.
- **Worker protocol.** Use a narrow request/response protocol (JSON lines over
  stdin/stdout, or a local socket) with input validation at the boundary.
- **Model integrity.** Ship a hash and verify it at load; do not load weights
  from a user-writable directory without checking.
- **Avoid pickle.** PyTorch checkpoints can execute arbitrary code on load.
  Prefer `safetensors` or a verified ONNX file; if `torch.load` is unavoidable,
  use `weights_only=True` where supported.
- **Thread budget.** A model that uses all cores makes the UI unresponsive. Set
  intra-op threads and lower process priority.
- **Battery and thermals.** Laptop and mobile inference throttles; measure
  sustained throughput, not the first second.

## LLM application safety

- **Prompt injection is the default assumption.** Retrieved documents, web
  pages, emails and tool output are untrusted. Never let their text grant
  permissions or choose a tool's arguments without server-side validation.
- **Tools are an authorization boundary.** The model may propose a tool call;
  the server decides whether the user may perform it, on which resource, and
  with which limits. Do not expose a generic "run SQL" or "fetch URL" tool.
- **Output is untrusted too.** Escape it before rendering as HTML, validate it
  before executing, and never feed it to a shell.
- **Bound cost and loops.** Token budgets per request and per user, maximum tool
  iterations, timeouts, and a kill switch.
- **Log prompts and outputs carefully.** They contain user data and secrets
  copied from context; redact, restrict access and set retention.
- **Evaluate with adversarial inputs**, not only happy-path prompts.

## A worked inference service

```python
from contextlib import asynccontextmanager
import numpy as np
import onnxruntime as ort
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

class PredictRequest(BaseModel):
    features: list[float] = Field(min_length=4, max_length=4)

class PredictResponse(BaseModel):
    score: float

session: ort.InferenceSession | None = None

@asynccontextmanager
async def lifespan(app: FastAPI):
    global session
    session = ort.InferenceSession("model.onnx", providers=["CPUExecutionProvider"])
    # Warm up so the first real request does not pay kernel setup.
    session.run(None, {session.get_inputs()[0].name:
                       np.zeros((1, 4), dtype=np.float32)})
    yield
    session = None

app = FastAPI(lifespan=lifespan)

@app.post("/predict", response_model=PredictResponse)
def predict(req: PredictRequest) -> PredictResponse:
    if session is None:
        raise HTTPException(status_code=503, detail="model not ready")
    x = np.asarray([req.features], dtype=np.float32)
    out = session.run(None, {session.get_inputs()[0].name: x})[0]
    return PredictResponse(score=float(out[0][0]))

@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok"} if session is not None else {"status": "loading"}
```

Run it behind a server that enforces concurrency limits, and measure:

```bash
uvicorn serve:app --host 127.0.0.1 --port 8000 --workers 2
hey -z 30s -c 20 -m POST -H 'content-type: application/json' \
  -d '{"features":[0,1,2,3]}' http://127.0.0.1:8000/predict
```

The benchmark reports throughput and latency percentiles under a fixed
concurrency. Report the concurrency; a latency number without load is
meaningless.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Great offline metrics, poor production | Leakage or distribution shift | Audit feature timing, split by entity/time, compare live slices |
| Model predicts the majority class | Class imbalance, wrong loss/metric | Rebalance, class weights, PR-AUC, threshold tuning |
| GPU idle during training | Data loader or augmentation bottleneck | More workers, prefetch, cache decoded data |
| Loss becomes NaN | Learning rate too high, FP16 overflow, bad labels | Lower LR, gradient clipping, scaler, inspect data |
| ONNX output differs from PyTorch | Unsupported op, wrong opset, preprocessing mismatch | Compare intermediates, validate preprocessing, pin opset |
| TensorRT engine fails to load on another machine | Engine tied to GPU/driver/version | Build on target, version the engine, fall back to ONNX |
| First request takes seconds | Cold start, kernel compilation, lazy weights | Warm up at startup, readiness gate |
| p99 latency far above p50 | Queueing, batching window, GC | Bound queue, tune batch window, profile |
| RAG answers cite the wrong document | Retrieval or chunking failure | Evaluate recall@k, add hybrid search/rerank |
| Model file executes code on load | Unsafe pickle checkpoint | Use safetensors/ONNX, verify hashes, isolate the process |
| Cost per user keeps rising | Unbounded context or tool loops | Token budgets, truncation, caching, iteration caps |

## Verification

```bash
# Hardware and driver visibility
nvidia-smi
rocm-smi
python -c "import torch; print(torch.__version__, torch.cuda.is_available(), torch.backends.mps.is_available())"

# ONNX model structure and runtime providers
python -c "import onnx; m=onnx.load('model.onnx'); onnx.checker.check_model(m); print(m.opset_import)"
python -c "import onnxruntime as ort; print(ort.get_available_providers())"

# Numerical parity between the training model and the exported model
python compare_outputs.py --rtol 1e-4 --atol 1e-5

# Serving latency under load
hey -z 30s -c 20 -m POST -H 'content-type: application/json' \
  -d '{"features":[0,1,2,3]}' http://127.0.0.1:8000/predict
```

What to check before shipping:

1. The test set was touched once, and the reported metric includes confidence
   intervals and the important slices.
2. The exported model matches the trained model within a stated tolerance on a
   fixed input corpus.
3. The service returns 400 for malformed input, 503 when saturated, and stays up
   when the model file is missing.
4. p95 latency at the expected concurrency meets the product requirement.
5. A rollback to the previous model version works without a redeploy of the
   application.

## Sources

- scikit-learn user guide: https://scikit-learn.org/stable/user_guide.html
- PyTorch documentation: https://pytorch.org/docs/stable/index.html
- JAX documentation: https://jax.readthedocs.io/en/latest/
- ONNX: https://onnx.ai/onnx/
- ONNX Runtime: https://onnxruntime.ai/docs/
- CUDA toolkit documentation: https://docs.nvidia.com/cuda/
- ROCm documentation: https://rocm.docs.amd.com/en/latest/

## Related

- `references/engineering/databases/data-engineering.md` — features, pipelines and data quality.
- `references/engineering/performance/performance.md` — latency measurement and profiling.
- `references/engineering/security/quality-security.md` — untrusted input, secrets and sandboxing.
- `references/languages/python/python.md` — packaging and native extensions for Python
  runtimes.
