# Steering LLMs deployment

The production deployment serves only the activation-steering research lab under
the **Steering LLMs** name. It does not register the SecondThought home,
Community, Evaluation, extension-download, or extension-service routes.

## Deployed architecture

- CloudFormation stack: `steering-llms-dev`
- Region: `us-east-2`
- Compute: one CPU-only `m7i-flex.large` EC2 instance
- Storage: encrypted 40 GiB gp3 root volume and persistent Docker model cache
- Model: pinned `Qwen/Qwen2.5-0.5B-Instruct`, CPU float32
- Access: Caddy HTTPS proxy with a stable Elastic IP and `sslip.io` hostname
- Administration: AWS Systems Manager; SSH is not exposed
- Source delivery: private, encrypted S3 bucket with 30-day object expiration
- Isolation: dedicated VPC, public subnet, route table, security group, IAM role,
  instance profile, bucket, and Elastic IP

CloudFormation is defined in `deploy/aws/stack.yaml`. The instance installation
and release process is in `deploy/aws/install_release.sh`.

## Application release mode

The container sets:

```text
STEERING_LLMS_LAB_ONLY=true
SECONDTHOUGHT_WEBSITE_DEVICE=cpu
SECONDTHOUGHT_WEBSITE_PRECISION=float32
```

In lab-only mode `/` renders the activation-steering lab, `/explore` redirects
to `/`, and unrelated product pages are not registered. The health endpoints
are `/health/live` and `/health/ready`.

There is exactly one model worker. The generation queue, cancellation state,
and model hooks are process-local, so do not increase the Uvicorn worker count.

## Validate locally

```bash
STEERING_LLMS_LAB_ONLY=true .venv/bin/python -c \
  'from website.api.server import app; print(app.title, [r.path for r in app.routes])'

docker compose -f deploy/compose.yaml build
docker compose -f deploy/compose.yaml run --rm app python deploy/cache_model.py
docker compose -f deploy/compose.yaml up -d
curl --fail http://127.0.0.1:8001/health/ready
```

The model cache is a named Docker volume and survives container/release changes.

## Inspect the AWS deployment

All commands require the authenticated AWS CLI profile used for the account:

```bash
aws login --profile steering-llms-dev --region us-east-2

aws cloudformation describe-stacks \
  --profile steering-llms-dev \
  --region us-east-2 \
  --stack-name steering-llms-dev

aws ssm describe-instance-information \
  --profile steering-llms-dev \
  --region us-east-2 \
  --filters Key=tag:Name,Values=steering-llms-dev
```

The public hostname and IP are stack outputs named `PublicHost` and `PublicIp`.
The hostname uses a third-party wildcard DNS service; replace it with a domain
you control before treating this as a durable production identity.

## Release updates

Pushes to `master` that change runtime or deployment files run
`.github/workflows/deploy-steering-llms.yml`. GitHub exchanges its OIDC token for
short-lived AWS credentials; the repository has no long-lived AWS keys or
deployment secrets. The IAM trust is restricted to this repository's immutable
ID, owner ID, and `master` branch.

The workflow calls `deploy/aws/deploy_release.sh`, which can also be run from an
authenticated local shell. It packages a credential-free source archive,
uploads it under `releases/` in the stack's private bucket, invokes the installer
through Systems Manager, waits for completion, and checks public HTTPS readiness.

Manual workflow runs are available under **Actions → Deploy Steering LLMs → Run
workflow** in GitHub. The workflow concurrency group serializes releases rather
than interrupting an in-progress model deployment.

The installer builds before replacing the running containers, validates the
catalog, caches the pinned model, waits for model readiness, and then starts the
HTTPS proxy. The app and proxy use `restart=unless-stopped` and return after an
instance reboot.

## Cost and lifecycle

The instance, 40 GiB gp3 volume, and public IPv4 address incur charges while
deployed. Stopping EC2 stops instance-compute charges but retains storage and
public IPv4 charges. Stopping also makes the site unavailable. Terminating the
instance outside CloudFormation leaves the stack inconsistent.

For permanent removal, first empty the deployment bucket, then delete the
CloudFormation stack. The bucket is retained by the template to prevent an
accidental stack deletion from discarding release archives.

Do not use the GPU Compose override unless CPU measurements demonstrate a real
need. The 0.5B model is intentionally deployed on CPU.
