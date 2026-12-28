#!/usr/bin/env bash
set -euo pipefail

region=${AWS_REGION:-us-east-2}
stack_name=${STACK_NAME:-steering-llms-dev}
release_id=${RELEASE_ID:-manual-$(date -u +%Y%m%d-%H%M%S)}

if [[ ! $release_id =~ ^[A-Za-z0-9._-]{1,80}$ ]]; then
  echo "RELEASE_ID must contain only letters, numbers, dots, underscores, or hyphens" >&2
  exit 2
fi

stack_output() {
  aws cloudformation describe-stacks \
    --region "$region" \
    --stack-name "$stack_name" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue | [0]" \
    --output text
}

bucket=$(stack_output SourceBucketName)
instance_id=$(stack_output InstanceId)
public_host=$(stack_output PublicHost)
archive=${RUNNER_TEMP:-/tmp}/steering-llms-${release_id}.tar.gz
s3_uri=s3://${bucket}/releases/${release_id}.tar.gz
bootstrap_dir=/tmp/steering-llms-bootstrap-${release_id}

python3 deploy/package_source.py --output "$archive"
aws s3 cp "$archive" "$s3_uri" --region "$region" --only-show-errors

parameters=$(python3 - "$s3_uri" "$region" "$public_host" "$release_id" "$bootstrap_dir" <<'PY'
import json
import sys

s3_uri, region, public_host, release_id, bootstrap_dir = sys.argv[1:]
archive = f"{bootstrap_dir}/source.tar.gz"
commands = [
    "set -eu",
    f"mkdir -p {bootstrap_dir}",
    f"aws s3 cp {s3_uri} {archive} --region {region}",
    f"tar -xzf {archive} -C {bootstrap_dir} --strip-components=1",
    f"chmod +x {bootstrap_dir}/deploy/aws/install_release.sh",
    f"{bootstrap_dir}/deploy/aws/install_release.sh {s3_uri} {region} {public_host} {release_id}",
]
print(json.dumps({"commands": commands}, separators=(",", ":")))
PY
)

command_id=$(aws ssm send-command \
  --region "$region" \
  --instance-ids "$instance_id" \
  --document-name AWS-RunShellScript \
  --timeout-seconds 3600 \
  --comment "Deploy Steering LLMs ${release_id}" \
  --parameters "$parameters" \
  --query Command.CommandId \
  --output text)

echo "SSM deployment command: $command_id"
for _ in $(seq 1 180); do
  invocation=$(aws ssm get-command-invocation \
    --region "$region" \
    --command-id "$command_id" \
    --instance-id "$instance_id" \
    --output json 2>/dev/null || true)
  if [[ -z $invocation ]]; then
    sleep 10
    continue
  fi
  status=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["Status"])' <<<"$invocation")
  case "$status" in
    Success)
      python3 -c 'import json,sys; print(json.load(sys.stdin).get("StandardOutputContent", ""))' <<<"$invocation"
      break
      ;;
    Cancelled|Cancelling|Failed|TimedOut)
      python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("StandardOutputContent", "")); print(d.get("StandardErrorContent", ""), file=sys.stderr)' <<<"$invocation"
      exit 1
      ;;
    *) sleep 10 ;;
  esac
done

if [[ ${status:-} != Success ]]; then
  echo "Deployment command did not finish within 30 minutes" >&2
  exit 1
fi

curl --fail --silent --show-error \
  --retry 12 --retry-delay 5 --retry-all-errors \
  "https://${public_host}/health/ready"
echo
for path in / /explore /community /evaluation /assets/eval-results.json; do
  curl --fail --silent --show-error --output /dev/null "https://${public_host}${path}"
done
curl --fail --silent --show-error "https://${public_host}/downloads/SecondThought-Extension.zip" |
  python3 -c '
import io, sys, zipfile
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as bundle:
    required = {
        "SecondThought/extension/frontend/manifest.json",
        "SecondThought/extension/api/server.py",
        "SecondThought/SecondThought-Setup-macOS.command",
        "SecondThought/SecondThought-Setup-Windows.cmd",
    }
    if not required.issubset(bundle.namelist()) or bundle.testzip() is not None:
        raise SystemExit("The published extension ZIP is invalid")
'
echo "SecondThought deployed: https://${public_host}/"
if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
  printf '### SecondThought deployment\n\n[Open SecondThought](https://%s/) · [Steering Lab](https://%s/explore) · [Extension setup](https://%s/community#install)\n' \
    "$public_host" "$public_host" "$public_host" >> "$GITHUB_STEP_SUMMARY"
fi
