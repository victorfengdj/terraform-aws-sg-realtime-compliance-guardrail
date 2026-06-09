# ── EventBridge Rule — detect security group inbound rule changes ─────────────
# CloudTrail records every AuthorizeSecurityGroupIngress API call.
# EventBridge fires this rule instantly, passing the full CloudTrail event
# detail to the Lambda so it can inspect the exact ports and CIDRs added.
#
# PREREQUISITE: CloudTrail must be enabled in this account and region.
# Without CloudTrail, EventBridge cannot receive EC2 API call events.
# ─────────────────────────────────────────────────────────────────────────────
resource "aws_cloudwatch_event_rule" "sg_changes" {
  name        = "DetectSecurityGroupChange"
  description = "Fires on every AuthorizeSecurityGroupIngress API call to enforce port compliance"

  event_pattern = jsonencode({
    source      = ["aws.ec2"]
    detail-type = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["ec2.amazonaws.com"]
      eventName   = ["AuthorizeSecurityGroupIngress"]
    }
  })
}

# Route matching events to the guardrail Lambda.
resource "aws_cloudwatch_event_target" "lambda" {
  rule = aws_cloudwatch_event_rule.sg_changes.name
  arn  = aws_lambda_function.guardrail.arn
}

# Grant EventBridge permission to invoke the Lambda function.
resource "aws_lambda_permission" "eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.guardrail.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.sg_changes.arn
}
