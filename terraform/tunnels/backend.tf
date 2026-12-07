# State lives in the private R2 bucket dotfiles-tfstate through the S3
# backend; R2 evaluates `If-None-Match` atomically, which use_lockfile relies
# on. The bucket and its token live outside this configuration, which cannot
# hold its own state. packages/host-tunnels exports their S3 credentials and
# the account's R2 endpoint (AWS_ENDPOINT_URL_S3) from
# secrets/terraform-state.age.
terraform {
  backend "s3" {
    bucket       = "dotfiles-tfstate"
    key          = "tunnels/terraform.tfstate"
    region       = "auto"
    use_lockfile = true

    # R2 is not AWS: no STS, IMDS, region list or account lookup, and it
    # rejects the AWS SDK's default checksum headers.
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}
