variable "log_analytics_workspace_id" {
  type        = string
  description = <<-EOT
    The Log Analytics workspace this Fusion rule belongs to. Required and force-new.

    Wire this from the Sentinel onboarding module's `workspace_id` output rather than from
    the workspace module's `id`. Both carry the same value, but reading it through the onboarding
    module makes Terraform order onboarding before this rule — and a rule created against a
    workspace that has not been onboarded fails at apply. The provider's own example for this
    resource chains it exactly that way.

    It takes the workspace's ARM Resource ID. Note that `azurerm_log_analytics_workspace` also
    exports an attribute literally named `workspace_id`, which is the customer/GUID identifier
    and is not what belongs here — a bare GUID is rejected at plan time.
  EOT

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]OperationalInsights/workspaces/[^/]+$", var.log_analytics_workspace_id))
    error_message = "log_analytics_workspace_id must be a complete Log Analytics workspace ARM Resource ID of the form /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<name>. THE CHECK IS ANCHORED AT BOTH ENDS: nothing may be appended AND nothing may be prepended. The end anchor matters because this rule OWN ID extends the same path with /providers/Microsoft.SecurityInsights/alertRules/<name>, and must not be accepted here. Prefer the Sentinel onboarding module workspace_id output; a bare GUID is the workspace customer ID and is a different thing entirely."
  }
}

variable "alert_rule_template_guid" {
  type        = string
  description = <<-EOT
    The GUID of the Fusion alert rule template this rule instantiates. Required and force-new.

    Fusion is Microsoft's multi-stage attack detection: it correlates low-fidelity signals from
    many sources into a single high-confidence incident. You do not write the correlation logic —
    the template is the detection, and this resource enables and tunes it.

    The GUID comes from the Fusion alert rule template in the workspace's template gallery.
    There is one Fusion template per workspace in normal use, so this is usually a single fixed
    value rather than something that varies per environment.

    Validated as a GUID shape only. Whether the GUID names a Fusion template — as opposed to a
    scheduled or NRT template — is not knowable at plan time, and using the wrong kind fails at
    apply.
  EOT

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.alert_rule_template_guid))
    error_message = "alert_rule_template_guid must be a GUID, for example f71aba3d-28fb-450b-b192-4e76a83015c8."
  }
}

variable "enabled" {
  type        = bool
  default     = true
  description = <<-EOT
    Whether the Fusion rule is enabled. Defaults to `true`, matching the provider.

    This module keeps that default deliberately. Everywhere else in this suite the secure
    default is the closed one, but a detection rule inverts that: the risky configuration is a
    rule that exists and does not fire. `false` here means the multi-stage attack detection is
    present in the workspace and silent, which is exactly the state that survives a review of
    "is the rule configured?" while failing a review of "is it working?".

    `is_active` is emitted so the distinction is visible in a state review.
  EOT
}

# DELIBERATELY NOT EXPOSED: `name`.
#
# The pinned provider's schema still accepts a `name` on this resource, but it carries a
# deprecation flag, and the provider states plainly that the field will be removed in v5.0.
# Reading the attribute back is enough to raise a deprecation warning at `terraform validate`.
#
# So this module offers no `name` input and emits no `name` output. Exposing a field that
# disappears at the next major version would hand callers a migration they did not ask for, and
# the service names the rule perfectly well on its own. An existing rule can still be imported —
# its ARM name is part of its Resource ID either way.

variable "source_signals" {
  type = list(object({
    name    = string
    enabled = optional(bool)
    sub_type = optional(list(object({
      name               = string
      enabled            = optional(bool)
      severities_allowed = list(string)
    })), [])
  }))
  default = []

  description = <<-EOT
    Optional per-source-signal tuning for the Fusion detection.

    Leave this empty and the template's own source configuration applies, which is the right
    starting point: Fusion's value is Microsoft's correlation across sources, and narrowing the
    sources narrows the detection.

    So treat every entry here as a reduction in coverage unless it is only re-stating a
    default. Setting a source's `enabled` to `false`, or trimming a sub-type's
    `severities_allowed`, removes signal from the correlation — the incidents you stop seeing are
    not logged anywhere as suppressed.

    Modelled as an ORDERED LIST rather than this suite's usual keyed map, because the provider's
    `source` and `sub_type` are positional list blocks and the signal names come from the Fusion
    template rather than from the caller — there is no caller-chosen key to build a map on.

    Fields:
      * name - REQUIRED. The Fusion source signal's name, from the Fusion template. Not
        validated against a list here: the set of source signals is a service concern that
        changes as Microsoft adds detections, so a hard-coded enum would eventually reject a
        valid current value.
      * enabled - defaults to true in the provider.
      * sub_type - optional per-subtype tuning:
          * name - REQUIRED. From the template, and unvalidated for the same reason.
          * enabled - defaults to true in the provider.
          * severities_allowed - REQUIRED. Which severities of this subtype feed the
            correlation. High / Medium / Low / Informational, validated, at least one.

    `severities_allowed` is the field most likely to be set too narrowly. A Fusion detection
    correlates weak signals, so excluding `Low` and `Informational` from a subtype can remove
    precisely the evidence the correlation needed.
  EOT

  validation {
    condition     = alltrue([for s in var.source_signals : length(trimspace(s.name)) > 0])
    error_message = "Every source_signals entry must have a non-empty name — the Fusion source signal's name from the Fusion template."
  }

  validation {
    condition     = length(distinct([for s in var.source_signals : s.name])) == length(var.source_signals)
    error_message = "source_signals must not contain two entries with the same name."
  }

  validation {
    condition = alltrue(flatten([
      for s in var.source_signals : [
        for t in coalesce(s.sub_type, []) : length(trimspace(t.name)) > 0
      ]
    ]))
    error_message = "Every sub_type entry must have a non-empty name — the source subtype's name from the Fusion template."
  }

  validation {
    condition = alltrue(flatten([
      for s in var.source_signals : [
        for t in coalesce(s.sub_type, []) : length(t.severities_allowed) > 0
      ]
    ]))
    error_message = "Every sub_type must allow at least one severity. An empty severities_allowed would silently remove that subtype's signal from the Fusion correlation."
  }

  validation {
    condition = alltrue(flatten([
      for s in var.source_signals : [
        for t in coalesce(s.sub_type, []) : [
          for sev in t.severities_allowed : contains(["High", "Medium", "Low", "Informational"], sev)
        ]
      ]
    ]))
    error_message = "sub_type.severities_allowed entries must each be one of: High, Medium, Low, Informational."
  }
}

variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default     = null
  description = <<-EOT
    Operation timeouts. All four operations exist here — `enabled` and the source tuning update
    in place, so unlike some resources in this family this one has a real update path.
  EOT
}

# There is no `tags` variable. The provider exposes none on Sentinel alert rules — tag the
# Log Analytics workspace instead.
