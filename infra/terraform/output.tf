output "api_endpoint" { value = aws_apigatewayv2_stage.prod.invoke_url }
output "raw_bucket"   { value = aws_s3_bucket.raw.bucket }
output "lake_bucket"  { value = aws_s3_bucket.lake.bucket }
output "glue_db"      { value = aws_glue_catalog_database.db.name }
