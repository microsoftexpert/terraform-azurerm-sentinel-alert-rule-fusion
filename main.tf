# A Sentinel Fusion alert rule — Microsoft's multi-stage attack detection.
#
# The template is the detection; this resource enables it and, optionally, narrows which source
# signals feed the correlation. Narrowing is a reduction in coverage, which is why the module
# defaults to supplying no source tuning at all.
resource "azurerm_sentinel_alert_rule_fusion" "this" {
  log_analytics_workspace_id = var.log_analytics_workspace_id
  alert_rule_template_guid   = var.alert_rule_template_guid

  enabled = var.enabled

  # `name` is deliberately not set. The provider deprecates it and removes it in v5.0, and merely
  # reading the attribute back raises a validate warning. See variables.tf.

  # Ordered lists, matching the provider's positional blocks. The signal names come from the
  # Fusion template, so there is no caller-chosen key a map could be built on.
  dynamic "source" {
    for_each = var.source_signals

    content {
      name    = source.value.name
      enabled = try(source.value.enabled, null)

      dynamic "sub_type" {
        for_each = coalesce(try(source.value.sub_type, []), [])

        content {
          name               = sub_type.value.name
          enabled            = try(sub_type.value.enabled, null)
          severities_allowed = sub_type.value.severities_allowed
        }
      }
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
