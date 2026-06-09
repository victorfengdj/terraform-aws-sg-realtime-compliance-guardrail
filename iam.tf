# ── IAM Role — Lambda execution role ─────────────────────────────────────────
resource "aws_iam_role" "guardrail" {
  name = "realtime-compliance-guardrail-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

# Basic Lambda execution — allows writing logs to CloudWatch Logs.
resource "aws_iam_role_policy_attachment" "guardrail_basic" {
  role       = aws_iam_role.guardrail.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Custom inline policy — grants only the EC2 permissions Lambda needs.
# ec2:RevokeSecurityGroupIngress — remove the non-compliant inbound rule.
# ec2:DescribeSecurityGroups     — verify group state before/after remediation.
resource "aws_iam_role_policy" "guardrail_ec2" {
  name = "allowToRevokeSecurityGroupIngress"
  role = aws_iam_role.guardrail.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RevokeSecurityGroupIngress"
        Effect = "Allow"
        Action = [
          "ec2:RevokeSecurityGroupIngress",
          "ec2:DescribeSecurityGroups"
        ]
        # Scoped to the current account to prevent cross-account misuse.
        Resource = "arn:aws:ec2:${var.aws_region}:${data.aws_caller_identity.current.account_id}:security-group/*"
      }
    ]
  })
}
