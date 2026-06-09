output "lambda_arn" {
  description = "ARN of the compliance guardrail Lambda function"
  value       = aws_lambda_function.guardrail.arn
}

output "eventbridge_rule_arn" {
  description = "ARN of the EventBridge rule that triggers the guardrail"
  value       = aws_cloudwatch_event_rule.sg_changes.arn
}

output "lambda_role_arn" {
  description = "ARN of the Lambda IAM execution role"
  value       = aws_iam_role.guardrail.arn
}
