# terraform-aws-sg-realtime-compliance-guardrail

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC?logo=terraform)
![Python](https://img.shields.io/badge/Python-3.14-3776AB?logo=python)
![AWS Lambda](https://img.shields.io/badge/AWS-Lambda-FF9900?logo=amazon-aws)

Terraform module that deploys a real-time event-driven guardrail to automatically revoke
security group inbound rules that expose blocked ports to the public internet — triggered
within seconds of the API call being made.

---

## Project Abstract

A single misconfigured security group rule can expose critical management ports — FTP,
SSH, Telnet, or RDP — directly to the public internet, creating an immediate attack surface.
Traditional compliance tools scan on a schedule and may not detect the exposure for hours.

`terraform-aws-sg-realtime-compliance-guardrail` eliminates that window. Every
`AuthorizeSecurityGroupIngress` API call is captured by CloudTrail, matched by EventBridge,
and evaluated by a Lambda function within seconds. If the new rule opens a blocked port to
`0.0.0.0/0` or `::/0`, it is revoked immediately — before any attacker can reach it.

The blocked port list is fully configurable via the `blocked_ports` Terraform variable.
No code changes are required to add or remove ports.

---

## Architecture Blueprint

```
Engineer or automation calls:
  ec2:AuthorizeSecurityGroupIngress
        │
        ▼
┌──────────────────────┐
│  AWS CloudTrail      │  records every EC2 management API call
└──────────┬───────────┘
           │  event stream
           ▼
┌──────────────────────────────────────────┐
│  Amazon EventBridge (event rule)         │
│  source      = aws.ec2                   │
│  detail-type = AWS API Call via CloudTrail│
│  eventName   = AuthorizeSecurityGroupIngress│
└──────────┬───────────────────────────────┘
           │  invoke (real-time, no delay)
           ▼
┌──────────────────────────────────────────────────────────────┐
│  AWS Lambda  (Python 3.14)                                   │
│  ──────────────────────────────────────────────────────────  │
│  1. Extract security group ID + new inbound rules            │
│     from the CloudTrail event detail                         │
│  2. For each rule:                                           │
│     a. Check if any port falls in BLOCKED_PORTS              │
│     b. Check if CIDR is 0.0.0.0/0 or ::/0                   │
│  3. Violation found → ec2:RevokeSecurityGroupIngress         │
│  4. Compliant → log and exit, no action taken                │
└──────────────────────────────────────────────────────────────┘
           │
           ▼
  Rule revoked within seconds of the API call
  Full audit trail in CloudWatch Logs
```

| Component | Technology | Role |
|---|---|---|
| Event source | AWS CloudTrail + Amazon EventBridge | Captures every `AuthorizeSecurityGroupIngress` call in real time |
| Compliance logic | AWS Lambda (Python 3.14) | Evaluates rules; revokes violations immediately |
| Blocked port config | Lambda environment variable (`BLOCKED_PORTS`) | Configurable list set by Terraform — no code changes needed |
| IAM | Least-privilege inline policy | Scoped to `ec2:RevokeSecurityGroupIngress` and `ec2:DescribeSecurityGroups` only |
| Infrastructure-as-Code | Terraform ≥ 1.12 | All resources declared, version-controlled, and reproducible |
| Remote state | HCP Terraform Cloud | State locking and team collaboration |

### Default blocked ports

| Port | Service | Why it is blocked |
|---|---|---|
| 21 | FTP | Plaintext protocol — credentials transmitted in clear text |
| 22 | SSH | High-value brute-force target — access should go via VPN or AWS SSM Session Manager |
| 23 | Telnet | Plaintext — no legitimate use case in modern infrastructure |
| 3389 | RDP | Primary entry point for ransomware attacks against Windows hosts |

Override the defaults by setting the `blocked_ports` Terraform variable.

### Lambda decision logic

```
for each inbound rule in the CloudTrail event:
    if rule.port ∈ BLOCKED_PORTS
    AND rule.cidr ∈ {0.0.0.0/0, ::/0}:
        → ec2:RevokeSecurityGroupIngress  (immediate)
        → log VIOLATION + action taken
    else:
        → log COMPLIANT, no action
```

The Lambda processes the exact CloudTrail event payload, so it revokes only the specific
rule that violated policy — not the entire security group.

---

## Usage

### As a Terraform module

```hcl
module "sg_compliance_guardrail" {
  source = "github.com/victorfengdj/terraform-aws-sg-realtime-compliance-guardrail"

  blocked_ports      = [21, 22, 23, 3389]
  lambda_timeout     = 10
  lambda_memory_size = 128
}
```

### As a standalone deployment

```bash
git clone https://github.com/victorfengdj/terraform-aws-sg-realtime-compliance-guardrail.git
cd terraform-aws-sg-realtime-compliance-guardrail
# edit terraform.tf: set organization to your own HCP Terraform org
terraform login        # authenticate with HCP Terraform (one-time)
terraform init
terraform plan
terraform apply
```

---

## Deployment Instructions

### Prerequisites

| Requirement | Version / Detail |
|---|---|
| [Terraform CLI](https://developer.hashicorp.com/terraform/downloads) | ≥ 1.12 |
| AWS provider | ~> 6.0 |
| archive provider | ~> 2.7 |
| CloudTrail enabled | Must be active in the target region — EventBridge cannot receive EC2 API call events without it |

### Credentials & secrets handling

This project stores no secrets in the repository, in Terraform state, or at runtime.

| Layer | Mechanism | Detail |
|---|---|---|
| Remote state | HCP Terraform | org — edit `organization` in `terraform.tf` to your own HCP Terraform org; workspace — defaults to `terraform-aws-sg-realtime-compliance-guardrail` (project `aws`). State is stored remotely, encrypted at rest, with access restricted to the workspace |
| Deployment credentials | HCP Terraform workspace environment variables, marked **Sensitive** | Write-only once saved — cannot be read back through the UI or API; never appear in the repository, plan output, or on a local machine. For production, [dynamic provider credentials](https://developer.hashicorp.com/terraform/cloud-docs/workspaces/dynamic-provider-credentials) (OIDC) are recommended — Terraform assumes a short-lived IAM role per run, so no static credentials are stored at all |

### Steps

```bash
# 1. Clone the repository
git clone https://github.com/victorfengdj/terraform-aws-sg-realtime-compliance-guardrail.git
cd terraform-aws-sg-realtime-compliance-guardrail

# 2. Point at your own HCP Terraform organization —
#    edit terraform.tf and replace organization = "change-to-your-org"
#    with your org name (adjust the workspace project/name if desired)

# 3. Authenticate with HCP Terraform (one-time setup)
terraform login

# 4. Initialise — downloads providers and connects to the remote workspace
terraform init

# 5. Preview the changes
terraform plan

# 6. Apply
terraform apply
```

### Importing existing resources

If the Lambda and EventBridge rule already exist in AWS, add `import {}` blocks to bring
them under Terraform state management without recreating them:

```hcl
import {
  to = aws_lambda_function.guardrail
  id = "realtime_compliance_guardrail"
}

import {
  to = aws_cloudwatch_event_rule.sg_changes
  id = "DetectSecurityGroupChange"
}
```

### Variables

| Variable | Default | Description |
|---|---|---|
| `aws_region` | `us-east-1` | AWS region to deploy all resources |
| `blocked_ports` | `[21, 22, 23, 3389]` | Ports that must not be exposed to `0.0.0.0/0` or `::/0` |
| `lambda_timeout` | `10` | Lambda timeout in seconds |
| `lambda_memory_size` | `128` | Lambda memory in MB |

### Outputs

| Output | Description |
|---|---|
| `lambda_arn` | ARN of the compliance guardrail Lambda function |
| `eventbridge_rule_arn` | ARN of the EventBridge rule that triggers the guardrail |
| `lambda_role_arn` | ARN of the Lambda IAM execution role |
