import json
import os
import urllib.request
import urllib.parse
import boto3

s3 = boto3.client("s3")
ALB_URL = os.environ["ALB_URL"]

def handler(event, context):
    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])

        response = s3.get_object(Bucket=bucket, Key=key)
        content = response["Body"].read().decode("utf-8", errors="ignore")

        error_lines = [
            line.strip()
            for line in content.splitlines()
            if "ERROR" in line.upper() or "PANIC" in line.upper()
        ]

        if error_lines:
            payload = json.dumps({
                "source": f"s3://{bucket}/{key}",
                "severity": "HIGH",
                "message": f"Found {len(error_lines)} error(s): {error_lines[0][:200]}"
            }).encode("utf-8")

            req = urllib.request.Request(
                f"{ALB_URL}/alerts",
                data=payload,
                headers={"Content-Type": "application/json"},
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                print(f"Alert posted to CloudGuard: {resp.status}")

    return {"statusCode": 200, "body": "Log scan complete"}
