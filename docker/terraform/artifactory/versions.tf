terraform {
  required_version = ">= 1.10"
  required_providers {
    platform = {
      source  = "jfrog/platform"
      version = "~> 2.0"
    }
  }
}

# The Artifactory address is a variable. The credential is not: set JFROG_ACCESS_TOKEN in the environment (an admin access token),
# never in a file. If your provider version wants it differently, see the provider's documentation.
provider "platform" {
  url = var.artifactory_url
}
