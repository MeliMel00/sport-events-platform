# CloudFront : le CDN devant le bucket. HTTPS, cache mondial, et seul lecteur du bucket.

# OAC = Origin Access Control : CloudFront signe ses requêtes vers S3 (SigV4),
# ce qui permet au bucket de reconnaître "c'est bien CloudFront".
resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "sport-events-platform-front"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# En-têtes de sécurité ajoutés à chaque réponse : le navigateur applique ces règles.
resource "aws_cloudfront_response_headers_policy" "security" {
  name = "sport-events-platform-front-security"

  security_headers_config {
    strict_transport_security { # HSTS : "ce site, toujours en HTTPS"
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      preload                    = true
      override                   = true
    }
    frame_options { # interdit d'afficher le site dans une iframe (clickjacking)
      frame_option = "DENY"
      override     = true
    }
    content_type_options { # le navigateur ne devine pas le type d'un fichier
      override = true
    }
    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }
  }
}

locals {
  origin_id = "s3-site"
}

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  comment             = "sport-events-platform front"
  default_root_object = "index.html"     # la page servie quand on tape juste le nom de domaine
  price_class         = "PriceClass_100" # Europe + Amérique du Nord : le moins cher

  origin {
    origin_id                = local.origin_id
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name # l'adresse du bucket (pas son ARN !)
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id           = local.origin_id
    viewer_protocol_policy     = "redirect-to-https" # http:// → https:// automatiquement
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = "658327ea-f89d-4fab-a63d-7e88639e58f6" # politique gérée AWS "CachingOptimized"
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id
  }

  # Application Angular (SPA) : toute URL inconnue renvoie index.html,
  # c'est Angular qui affiche la bonne page côté navigateur.
  custom_error_response {
    error_code         = 403 # S3 privé répond 403 (pas 404) pour un fichier absent
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true # domaine xxxx.cloudfront.net, HTTPS offert
  }
}
