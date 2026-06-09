# Current AWS account ID — used in IAM policy resource ARNs.
data "aws_caller_identity" "current" {}

# Zip the Lambda function code for deployment.
# Terraform rebuilds the zip and updates the function only when the source changes
# (tracked via source_code_hash).
data "archive_file" "guardrail" {
  type        = "zip"
  source_file = "${path.module}/lambda/lambda_function.py"
  output_path = "${path.module}/lambda/lambda_function.zip"
}
