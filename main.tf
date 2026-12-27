terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "bedrock_model_id" {
  description = "Amazon Bedrock foundation model ID"
  type        = string
  default     = "anthropic.claude-3-haiku-20240307-v1:0"
}

# 1. Amazon Bedrock Guardrail (Blocks Prompt Injection & Masks PII)
resource "aws_bedrock_guardrail" "ai_security_guardrail" {
  name                      = "enterprise-ai-security-guardrail"
  description               = "Blocks prompt attacks and redacts sensitive PII before model inference"
  blocked_input_messaging   = "Request blocked by AI security policy."
  blocked_outputs_messaging = "Response blocked by AI security policy."

  content_policy_config {
    filters_config {
      input_strength  = "HIGH"
      output_strength = "NONE"
      type            = "PROMPT_ATTACK"
    }
  }

  sensitive_information_policy_config {
    pii_entities_config {
      action = "ANONYMIZE"
      type   = "EMAIL"
    }
    pii_entities_config {
      action = "BLOCK"
      type   = "US_SOCIAL_SECURITY_NUMBER"
    }
    pii_entities_config {
      action = "BLOCK"
      type   = "CREDIT_DEBIT_CARD_NUMBER"
    }
  }
}

resource "aws_bedrock_guardrail_version" "ai_guardrail_v1" {
  description   = "Production v1 guardrail policy"
  guardrail_arn = aws_bedrock_guardrail.ai_security_guardrail.guardrail_arn
}

# 2. Least-Privilege IAM Role for AWS Lambda
resource "aws_iam_role" "ai_gateway_lambda_role" {
  name = "bedrock-ai-security-gateway-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = join(".", ["lambda", "amazonaws", "com"]) }
    }]
  })
}

resource "aws_iam_role_policy" "ai_gateway_least_privilege" {
  name = "bedrock-ai-gateway-policy"
  role = aws_iam_role.ai_gateway_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect   = "Allow"
        Action   = ["bedrock:InvokeModel"]
        Resource = "arn:aws:bedrock:us-east-1::foundation-model/${var.bedrock_model_id}"
      },
      {
        Effect   = "Allow"
        Action   = ["bedrock:ApplyGuardrail"]
        Resource = aws_bedrock_guardrail.ai_security_guardrail.guardrail_arn
      }
    ]
  })
}

# 3. Package Python Lambda Function Automatically
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/app.py"
  output_path = "${path.module}/deployment.zip"
}

# 4. AWS Lambda Function (Secure GenAI Proxy)
resource "aws_lambda_function" "ai_security_proxy" {
  function_name    = "bedrock-ai-security-proxy"
  role             = aws_iam_role.ai_gateway_lambda_role.arn
  handler          = "app.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      MODEL_ID          = var.bedrock_model_id
      GUARDRAIL_ID      = aws_bedrock_guardrail.ai_security_guardrail.guardrail_id
      GUARDRAIL_VERSION = aws_bedrock_guardrail_version.ai_guardrail_v1.version
    }
  }
}
