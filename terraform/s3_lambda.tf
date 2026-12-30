resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# 1. S3 Bucket for EC2 Log Archiving
resource "aws_s3_bucket" "logs_bucket" {
  bucket        = "${var.project_name}-ec2-logs-${random_id.bucket_suffix.hex}"
  force_destroy = true

  tags = { Name = "${var.project_name}-ec2-logs" }
}

# 2. IAM Role & Instance Profile so App EC2 can ship logs to S3
resource "aws_iam_role" "app_ec2_role" {
  name = "${var.project_name}-app-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = join(".", ["ec2", "amazonaws", "com"]) }
    }]
  })
}

resource "aws_iam_role_policy" "app_ec2_s3_policy" {
  name = "${var.project_name}-ec2-s3-write"
  role = aws_iam_role.app_ec2_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action   = ["s3:PutObject", "s3:ListBucket"]
      Effect   = "Allow"
      Resource = [aws_s3_bucket.logs_bucket.arn, "${aws_s3_bucket.logs_bucket.arn}/*"]
    }]
  })
}

resource "aws_iam_instance_profile" "app_ec2_profile" {
  name = "${var.project_name}-app-ec2-profile"
  role = aws_iam_role.app_ec2_role.name
}

# 3. Package Python Lambda code into a ZIP file
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/log_parser.py"
  output_path = "${path.module}/lambda_function.zip"
}

# 4. IAM Role for AWS Lambda
resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-lambda-log-parser-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = join(".", ["lambda", "amazonaws", "com"]) }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic_logs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_s3_read" {
  name = "${var.project_name}-lambda-s3-read"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action   = ["s3:GetObject"]
      Effect   = "Allow"
      Resource = "${aws_s3_bucket.logs_bucket.arn}/*"
    }]
  })
}

# 5. AWS Lambda Function
resource "aws_lambda_function" "log_parser" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "${var.project_name}-s3-log-parser"
  role             = aws_iam_role.lambda_role.arn
  handler          = "log_parser.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      ALB_URL = "http://${aws_lb.app_alb.dns_name}"
    }
  }
}

# 6. Allow S3 to trigger the Lambda function
resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowExecutionFromS3Bucket"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.log_parser.function_name
  principal     = join(".", ["s3", "amazonaws", "com"])
  source_arn    = aws_s3_bucket.logs_bucket.arn
}

resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.logs_bucket.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.log_parser.arn
    events              = ["s3:ObjectCreated:*"]
    filter_suffix       = ".log"
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

output "logs_bucket_name" {
  description = "S3 bucket storing archived EC2 logs"
  value       = aws_s3_bucket.logs_bucket.id
}
