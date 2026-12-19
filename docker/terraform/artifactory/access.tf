# One group and one permission per entry of var.repository_access: the group may READ that repository and nothing else. Two identities mapped
# to two such groups cannot use their access tokens on each other's repository, which is what examples/github-actions-artifactory-isolation.yml
# checks. The repositories must already exist (the platform provider does not create repositories).

resource "platform_group" "repository_reader" {
  for_each = var.repository_access

  name        = each.key
  description = "Read ${each.value} only (managed by the spiffe module)"
}

resource "platform_permission" "repository_reader" {
  for_each = var.repository_access

  name = "${each.key}-read-${each.value}"

  artifact = {
    actions = {
      groups = [{
        name        = platform_group.repository_reader[each.key].name
        permissions = ["READ"]
      }]
    }
    targets = [{
      name             = each.value
      include_patterns = ["**"]
    }]
  }
}
