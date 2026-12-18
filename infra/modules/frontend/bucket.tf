# Le bucket qui contient le site Angular compilé. Il reste PRIVÉ :
# personne ne le lit directement, seul CloudFront y a accès (via OAC, voir cdn.tf).

resource "aws_s3_bucket" "site" {
  bucket_prefix = "sport-events-platform-front-"
  force_destroy = true # on détruit tout en fin de session, fichiers compris
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket = aws_s3_bucket.site.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Seul CloudFront lit le bucket, et seulement NOTRE distribution (AWS:SourceArn) :
# sans la condition, n'importe quelle distribution de n'importe quel compte pourrait (confused deputy).
data "aws_iam_policy_document" "site" {
  statement {
    sid       = "CloudFrontLitLeSite"
    actions   = ["s3:GetObject"] # CloudFront ne fait que LIRE les fichiers
    resources = ["${aws_s3_bucket.site.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = data.aws_iam_policy_document.site.json

  depends_on = [aws_s3_bucket_public_access_block.site]
}
