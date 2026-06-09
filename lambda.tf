# ── Lambda Function — real-time compliance guardrail ─────────────────────────
# Triggered by EventBridge whenever an AuthorizeSecurityGroupIngress API call
# is recorded in CloudTrail. Checks whether any of the new rules expose a
# blocked port to the public internet and revokes them immediately.
resource "aws_lambda_function" "guardrail" {
  function_name    = "realtime_compliance_guardrail"
  description      = "Revokes security group inbound rules that expose blocked ports to the internet"
  role             = aws_iam_role.guardrail.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.14"
  timeout          = var.lambda_timeout
  memory_size      = var.lambda_memory_size
  filename         = data.archive_file.guardrail.output_path
  source_code_hash = data.archive_file.guardrail.output_base64sha256

  environment {
    variables = {
      # Comma-separated list of ports that must not be exposed to 0.0.0.0/0.
      # Lambda reads this at runtime so the blocked port list can be updated
      # via a terraform apply without changing any code.
      BLOCKED_PORTS = join(",", var.blocked_ports)
    }
  }
}
