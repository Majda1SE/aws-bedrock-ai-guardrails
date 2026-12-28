# AWS-Native Generative AI Security Guardrails (Amazon Bedrock + Terraform)

## Overview
This repository implements an **AWS-native AI security gateway** using **Amazon Bedrock Guardrails**, **AWS Lambda**, and **Terraform**. Every user prompt passes through automated security controls before reaching the foundation model, preventing prompt-injection attacks and sensitive data exposure.
![Architecture Diagram](<./proj 2.png>)

## How It Works
1. **User Request (`app.py`):** An AWS Lambda function receives a user prompt via JSON payload and invokes the **Amazon Bedrock Converse API** with `guardrailConfig` enforced.
2. **Prompt Attack & PII Filtering (`main.tf`):** **Amazon Bedrock Guardrails** inspects the prompt at `HIGH` strength for jailbreak/prompt-injection attacks, blocks Social Security and credit card numbers, and anonymizes email addresses before model processing.
3. **Least-Privilege IAM:** The Lambda execution role is scoped strictly to `bedrock:InvokeModel` on a single foundation model and `bedrock:ApplyGuardrail` on the specific guardrail ARN.

## Files in This Repository
* `main.tf` — Provisions the Amazon Bedrock Guardrail, versioned policy, least-privilege IAM role, and AWS Lambda function.
* `app.py` — Production Python 3.12 Lambda handler using `boto3` (`bedrock-runtime` Converse API) with guardrail intervention handling.

## Technologies Used
* **AWS Services:** Amazon Bedrock, Amazon Bedrock Guardrails, AWS Lambda, IAM, CloudWatch Logs
* **Languages & IaC:** Python 3.12 (`boto3`), Terraform (HCL)
