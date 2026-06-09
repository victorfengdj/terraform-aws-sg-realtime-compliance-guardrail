"""
Real-Time Security Group Compliance Guardrail
=============================================
Triggered by EventBridge whenever a CloudTrail AuthorizeSecurityGroupIngress
event is recorded — fires within seconds of the API call being made.

Logic:
  1. Extract the security group ID and new inbound rules from the CloudTrail event.
  2. For each rule, check whether it exposes a blocked port to the public internet
     (0.0.0.0/0 for IPv4 or ::/0 for IPv6).
  3. If a violation is found → immediately revoke the rule via ec2:RevokeSecurityGroupIngress.
  4. Log each decision so CloudWatch Logs provides a full audit trail.

Blocked ports are read from the BLOCKED_PORTS environment variable (comma-separated),
set by Terraform. Default covers the highest-risk management and legacy service ports:
  21  — FTP    (plaintext file transfer, credential exposure)
  22  — SSH    (brute-force target; access should be via VPN or SSM Session Manager)
  23  — Telnet (plaintext — no legitimate use case in modern infrastructure)
  3389 — RDP   (high-value target for ransomware; should never be internet-facing)

Add or remove ports via the blocked_ports Terraform variable — no code change required.
"""

import os
import json
import logging
import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ec2 = boto3.client("ec2")

# Read blocked ports once per cold start — the list only changes on terraform apply.
BLOCKED_PORTS = set(
    int(p.strip())
    for p in os.environ.get("BLOCKED_PORTS", "21,22,23,3389").split(",")
    if p.strip().isdigit()
)

# CIDRs that represent unrestricted internet access.
PUBLIC_CIDRS = {"0.0.0.0/0", "::/0"}


def is_public_internet(ip_ranges: list[dict], ipv6_ranges: list[dict]) -> bool:
    """Return True if any of the IP ranges represent unrestricted internet access."""
    for r in ip_ranges:
        if r.get("cidrIp") in PUBLIC_CIDRS:
            return True
    for r in ipv6_ranges:
        if r.get("cidrIpv6") in PUBLIC_CIDRS:
            return True
    return False


def revoke_rule(group_id: str, item: dict) -> None:
    """Revoke a single inbound rule from the security group."""
    clean_item = {
        "IpProtocol": item.get("ipProtocol"),
        "FromPort":   item.get("fromPort"),
        "ToPort":     item.get("toPort"),
        "IpRanges": [
            {"CidrIp": r.get("cidrIp")}
            for r in item.get("ipRanges", {}).get("items", [])
        ],
        "Ipv6Ranges": [
            {"CidrIpv6": r.get("cidrIpv6")}
            for r in item.get("ipv6Ranges", {}).get("items", [])
        ],
    }
    ec2.revoke_security_group_ingress(GroupId=group_id, IpPermissions=[clean_item])
    logger.info(
        f"REVOKED: group={group_id} port={item.get('fromPort')}-{item.get('toPort')} "
        f"protocol={item.get('ipProtocol')}"
    )


def lambda_handler(event: dict, context) -> dict:
    """
    Lambda entry point — processes a single EventBridge / CloudTrail event.
    Each invocation corresponds to one AuthorizeSecurityGroupIngress API call.
    """
    logger.info(f"Event received: {json.dumps(event)}")

    detail     = event.get("detail", {})
    group_id   = detail.get("requestParameters", {}).get("groupId")
    items      = detail.get("requestParameters", {}).get("ipPermissions", {}).get("items", [])
    actor      = detail.get("userIdentity", {}).get("arn", "unknown")
    event_time = detail.get("eventTime", "unknown")

    if not group_id:
        logger.warning("No groupId found in event — skipping")
        return {"status": "skipped", "reason": "no groupId"}

    logger.info(f"Evaluating {len(items)} rule(s) for group {group_id} (actor: {actor}, time: {event_time})")

    violations = 0
    for item in items:
        from_port  = item.get("fromPort")
        to_port    = item.get("toPort")
        ip_ranges  = item.get("ipRanges",  {}).get("items", [])
        ipv6_ranges = item.get("ipv6Ranges", {}).get("items", [])

        if from_port is None or to_port is None:
            continue

        # Check every port in the rule's range against the blocked list.
        blocked_hit = any(p in BLOCKED_PORTS for p in range(from_port, to_port + 1))

        if blocked_hit and is_public_internet(ip_ranges, ipv6_ranges):
            logger.warning(
                f"VIOLATION: group={group_id} port={from_port}-{to_port} "
                f"exposed to internet — revoking immediately"
            )
            try:
                revoke_rule(group_id, item)
                violations += 1
            except ClientError as e:
                logger.error(f"Failed to revoke rule: {e.response['Error']['Code']} — {e}")
                raise
        else:
            logger.info(f"COMPLIANT: group={group_id} port={from_port}-{to_port}")

    return {"status": "Execution Complete", "violations_revoked": violations}
