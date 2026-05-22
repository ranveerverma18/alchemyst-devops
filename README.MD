# Distributed Inferencing Prototype — DevOps Internship Assignment


### Project Summary
This project implements a distributed inferencing prototype on Google Cloud Platform using a multi-VM architecture.

The system exposes a public HTTP inference API through an engine VM while isolating model execution inside a private inference VM connected through an internal VPC subnet.

Worker-to-worker communication is handled through the iii RPC framework:
- a TypeScript caller-worker handles HTTP requests
- a Python inference-worker performs LLM inference

Terraform was used to provision infrastructure, while systemd services were used to ensure reliable worker orchestration and automatic recovery after reboots.

---

### Tech Stack
- Google Cloud Platform (Compute Engine, VPC, Firewall Rules)
- Terraform
- Python
- TypeScript / Node.js
- iii RPC framework
- systemd
- TinyLlama-1.1B-Chat-v1.0
- HuggingFace Transformers
- Linux (Ubuntu)

---


### Key Architecture Decisions
- The inference worker was isolated onto a private VM to reduce direct internet exposure and create a cleaner scaling boundary for model execution.

- Terraform was chosen for reproducible infrastructure provisioning and simplified teardown/redeployment.

- systemd services were used instead of manual terminal sessions to ensure workers automatically restart after crashes or VM reboots.

- A lightweight TinyLlama model was selected after encountering compatibility issues with Gemma GGUF deployments in the target VM environment.

- The caller-worker and inference-worker were separated to demonstrate RPC-based distributed worker communication.

---

## Architecture

```
                        Internet
                            │
                    POST /v1/chat/completions
                            │
                            ▼
┌───────────────────────────────────────────────────────────┐
│                  VPC: 10.0.0.0/16  (GCP us-central1)      │
│                                                           │
│   ┌─────────────────────────────────┐                     │
│   │        engine-vm (10.0.1.10)    │ ◄── Public IP       │
│   │        e2-medium                │    port 3111 only   │
│   │                                 │                     │
│   │  ┌─────────────────────────┐    │                     │
│   │  │  iii Engine (:49134)    │    │                     │
│   │  └────────────┬────────────┘    │                     │
│   │               │                 │                     │
│   │  ┌────────────▼────────────┐    │                     │
│   │  │  caller-worker (TS)     │    │                     │
│   │  │  http::run_inference_   │    │                     │
│   │  │  over_http              │    │                     │
│   │  │  inference::get_response│    │                     │
│   │  └─────────────────────────┘    │                     │
│   └──────────────┬──────────────────┘                     │
│                  │                                        │
│        WebSocket RPC (ws://10.0.1.10:49134)              │
│        via private subnet only                            │
│                  │                                        │
│   ┌──────────────▼──────────────────┐                     │
│   │      inference-vm (10.0.1.20)   │  No public IP       │
│   │      e2-standard-2              │  (private only)     │
│   │                                 │                     │
│   │  ┌─────────────────────────┐    │                     │
│   │  │  inference-worker (Py)  │    │                     │
│   │  │  inference::run_        │    │                     │
│   │  │  inference              │    │                     │
│   │  │  TinyLlama-1.1B-Chat    │    │                     │
│   │  └─────────────────────────┘    │                     │
│   └─────────────────────────────────┘                     │
└───────────────────────────────────────────────────────────┘
```

### RPC Call Flow

```
curl POST /v1/chat/completions
  └─► http::run_inference_over_http     (caller-worker, TypeScript, engine-vm)
        └─► inference::get_response     (caller-worker, TypeScript, engine-vm)
              └─► inference::run_inference  (inference-worker, Python, inference-vm)
                    └─► TinyLlama-1.1B-Chat model
                          └─► JSON response back up the chain
```

---

## Repo Structure

```
alchemyst-devops/
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── scripts/
│   ├── setup-engine-vm.sh
│   └── setup-inference-vm.sh
├── systemd/
│   ├── iii-engine.service
│   ├── caller-worker.service
│   └── inference-worker.service
|
├── README.md
|
└── .gitignore
```

---

## API Schema

**Endpoint:** `POST /v1/chat/completions`

### Request Body

```json
{
  "messages": [
    {
      "role": "user",
      "content": "Your prompt here"
    }
  ]
}
```

### Response

```json
{
  "result": {
    "response": "<model output>",
    "success": "You've connected two workers and they're interoperating seamlessly"
  }
}
```

---

## Verified curl Command

```bash
curl -X POST "http://136.114.186.146:3111/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"What is 2 + 2? Answer briefly."}]}'
```

### Verified Sample Response

```json
{
  "result": {
    "response": "2 + 2 = 4",
    "success": "You've connected two workers and they're interoperating seamlessly."
  }
}
```

---

## Security Boundary

The inference VM intentionally has no public IP and is reachable only through the private VPC subnet from the engine VM. This reduces the exposed attack surface and isolates model inference from direct internet access.

---

## Model Note

Initially attempted:

* `ggml-org/gemma-3-270m-GGUF`

However, during deployment multiple runtime compatibility issues were encountered involving:

* GGUF architecture incompatibility with the installed `transformers` version
* NumPy version conflicts with PyTorch and GGUF tooling
* HuggingFace gated access requirements for the Gemma model family
* Runtime instability during model loading on the target VM environment

To ensure successful end-to-end validation of the distributed worker mesh, RPC communication, HTTP inference pipeline, and multi-VM orchestration, the inference backend was switched to:

* `TinyLlama/TinyLlama-1.1B-Chat-v1.0`

The distributed architecture, RPC mesh, worker orchestration, HTTP gateway, and private networking setup remained unchanged.

---

## Redeploy From Scratch

### Prerequisites

* GCP account with billing enabled
* Terraform installed locally
* gcloud CLI installed and authenticated

### Step 1 — Authenticate GCP

```bash
gcloud auth login
gcloud auth application-default login
gcloud config set project YOUR_PROJECT_ID
gcloud services enable compute.googleapis.com
```

### VM Instances

The VM instances created using Terraform.

![VM Instances](./screenshots/vm_instances.png)

### Firewall Rules

The firewall rules configured for the distributed inference infrastructure.

![Firewall Rules](./screenshots/firewall_rules.png)


### Step 2 — Provision Infrastructure

```bash
cd terraform

cat > terraform.tfvars <<EOF
project_id     = "YOUR_GCP_PROJECT_ID"
ssh_public_key = "$(cat ~/.ssh/id_rsa.pub)"
EOF

terraform init
terraform apply
```

Expected outputs:

```text
engine_vm_public_ip      = "136.114.186.146"
inference_vm_internal_ip = "10.0.1.20"
```

![Terraform Apply Output](./screenshots/terraform_apply.png)

### Step 3 — Set Up Engine VM

```bash
ENGINE_IP=$(terraform output -raw engine_vm_public_ip)
ssh ubuntu@$136.114.186.146
```

On the engine VM:

```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt-get install -y nodejs git

pip3 install iii-sdk
(iii CLI installed via iii-sdk)

git clone https://github.com/Alchemyst-ai/hiring.git
cp -r hiring/may-2026/devops/quickstart ~/quickstart

cd ~/quickstart/workers/caller-worker
npm install
```

Copy and enable systemd services:

```bash
sudo cp ~/alchemyst-devops/systemd/iii-engine.service /etc/systemd/system/
sudo cp ~/alchemyst-devops/systemd/caller-worker.service /etc/systemd/system/

sudo systemctl daemon-reload
sudo systemctl enable iii-engine caller-worker
sudo systemctl start iii-engine
sleep 8
sudo systemctl start caller-worker
```

### Caller Worker Service Running

The caller-worker service started successfully using systemd.

![Caller Worker Started](./screenshots/caller_worker_start.png)




### Step 4 — Set Up Inference VM

```bash
ssh -J ubuntu@136.114.186.146 ubuntu@10.0.1.20
```

On the inference VM:

```bash
sudo apt update
sudo apt install -y python3 python3-pip python3-venv git

git clone https://github.com/Alchemyst-ai/hiring.git
cp -r hiring/may-2026/devops/quickstart ~/quickstart

cd ~/quickstart/workers/inference-worker

python3 -m venv venv
source venv/bin/activate

pip install -r requirements.txt
pip install torch transformers accelerate
```

Update the worker to use:

```python
model_id = "TinyLlama/TinyLlama-1.1B-Chat-v1.0"
```

Also ensure the worker connects to the engine VM:

```python
os.environ.get("III_URL", "ws://10.0.1.10:49134")
```

Enable systemd service:

```bash
sudo cp ~/alchemyst-devops/systemd/inference-worker.service /etc/systemd/system/

sudo systemctl daemon-reload
sudo systemctl enable inference-worker
sudo systemctl start inference-worker

sudo journalctl -fu inference-worker
```

### Inference Worker Logs

The inference-worker service running successfully and streaming logs via `journalctl`.

![Inference Worker Running](./screenshots/inference_worker.png)

The first startup downloads model weights and may take a few minutes.

### Step 5 — Test

```bash
curl -X POST "http://136.114.186.146:3111/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"What is 2 + 2? Answer briefly."}]}'
```

### Successful API Response

Successful response returned from the distributed inference API using the public engine endpoint.

![Successful Curl Response](./screenshots/curl_cmd.png)


### Tear Down

```bash
cd terraform
terraform destroy
```

---

## Final Outcome
The distributed inferencing stack was successfully deployed across multiple Google Cloud VMs using private VPC networking and RPC-based worker communication.

The final system supports:
- public HTTP inference requests
- distributed worker orchestration
- private inference execution
- systemd-based service persistence
- infrastructure reprovisioning through Terraform

End-to-end inference requests were successfully routed from the public API gateway to the isolated inference worker and returned valid LLM-generated responses.

---

## Lessons Learned

* Multi-VM orchestration became significantly easier once all services were managed consistently through systemd.
* GGUF compatibility across `transformers`, NumPy, and model architectures introduced deployment instability in constrained VM environments.
* Separating inference into a private-only VM created a cleaner scaling boundary and reduced direct internet exposure.
* Terraform outputs simplified cross-machine configuration and reduced manual deployment errors.

---

## Production Hardening

### What I would harden before putting this in production

1. **HTTPS/TLS**

   The API currently runs over plain HTTP on port 3111. In production this would sit behind a GCP HTTPS Load Balancer or an Nginx reverse proxy with TLS certificates.

2. **Authentication and Authorization**

   Anyone with the public IP can currently hit the API. I would add API key validation or place the service behind GCP API Gateway with OAuth2.

3. **Firewall Tightening**

   SSH access currently allows broad ingress during development. In production I would restrict SSH access to specific IP ranges or replace direct SSH entirely with GCP IAP.

4. **Secrets Management**

   Any secrets such as API keys or model access tokens would be stored in GCP Secret Manager and injected at runtime using VM service accounts.

5. **Observability and Alerting**

   The current observability setup uses in-memory exporters. In production I would integrate Cloud Logging, Cloud Monitoring, and alerting for latency, failures, and VM health.

6. **Health Checks and Auto-Healing**

   The engine VM would be placed behind a Managed Instance Group with health checks and automatic replacement for failed instances.

---

## What I would do differently if the model were 100x larger

1. **GPU-based inference**

   CPU inference would not be practical. I would move to GPU-enabled instances such as A100-backed VMs.

2. **Use vLLM or TensorRT-LLM**

   Instead of raw `transformers` inference, I would use optimized inference engines such as `vllm` for continuous batching and significantly improved throughput.

3. **Model sharding and tensor parallelism**

   A model at that scale would require multiple GPUs with tensor parallelism using DeepSpeed or distributed inference frameworks.

4. **Horizontal scaling of inference workers**

   Multiple inference-worker replicas could register under the same RPC function and scale horizontally behind internal load balancing.

5. **Persistent model storage**

   Model weights would be mounted from shared persistent storage such as GCP Filestore or object storage to avoid repeated downloads during instance startup.

