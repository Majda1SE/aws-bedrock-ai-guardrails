import json
import os
import boto3
from botocore.exceptions import ClientError

bedrock_runtime = boto3.client("bedrock-runtime", region_name="us-east-1")

MODEL_ID = os.environ.get("MODEL_ID", "anthropic.claude-3-haiku-20240307-v1:0")
GUARDRAIL_ID = os.environ.get("GUARDRAIL_ID")
GUARDRAIL_VERSION = os.environ.get("GUARDRAIL_VERSION", "1")


def lambda_handler(event, context):
    """Evaluates user prompts through Amazon Bedrock Guardrails before model inference."""
    try:
        body = json.loads(event.get("body", "{}")) if isinstance(event.get("body"), str) else event
        user_prompt = body.get("prompt", "").strip()

        if not user_prompt:
            return {
                "statusCode": 400,
                "body": json.dumps({"error": "Missing required 'prompt' field."}),
            }

        response = bedrock_runtime.converse(
            modelId=MODEL_ID,
            messages=[{"role": "user", "content": [{"text": user_prompt}]}],
            guardrailConfig={
                "guardrailIdentifier": GUARDRAIL_ID,
                "guardrailVersion": GUARDRAIL_VERSION,
            },
        )

        stop_reason = response.get("stopReason")
        output_text = response["output"]["message"]["content"][0]["text"]

        return {
            "statusCode": 200,
            "body": json.dumps({
                "status": "BLOCKED" if stop_reason == "guardrail_intervened" else "ALLOWED",
                "response": output_text,
            }),
        }

    except ClientError as exc:
        return {
            "statusCode": 502,
            "body": json.dumps({"error": "Bedrock service error", "detail": str(exc)}),
        }
