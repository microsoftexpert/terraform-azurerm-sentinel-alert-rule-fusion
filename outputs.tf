output "id" {
  value       = azurerm_sentinel_alert_rule_fusion.this.id
  description = "The Resource ID of the Fusion alert rule."
}

# There is deliberately no `name` output. The provider deprecates `name` on this resource and
# removes it in v5.0; reading the attribute is itself enough to raise a deprecation warning at
# `terraform validate`. The rule's ARM name is the last segment of `id` if you need it.

output "log_analytics_workspace_id" {
  value       = azurerm_sentinel_alert_rule_fusion.this.log_analytics_workspace_id
  description = "The workspace the rule belongs to. Force-new."
}

output "alert_rule_template_guid" {
  value       = azurerm_sentinel_alert_rule_fusion.this.alert_rule_template_guid
  description = "The Fusion template this rule instantiates. Force-new — the template IS the detection, so repointing it is a different detection, not a reconfiguration."
}

output "enabled" {
  value       = azurerm_sentinel_alert_rule_fusion.this.enabled
  description = "Whether the rule is enabled."
}

output "is_active" {
  value       = var.enabled
  description = "Derived, and the one to assert on: whether this Fusion detection will actually fire. A rule that exists with `enabled = false` passes a review asking whether it is configured and fails a review asking whether it works."
}

output "source_signal_names" {
  value       = [for s in var.source_signals : s.name]
  description = "The Fusion source signals this rule tunes explicitly, in order. Empty means the template's own source configuration applies — which is the recommended state, because every entry here narrows the correlation."
}

output "tunes_source_signals" {
  value       = length(var.source_signals) > 0
  description = "Derived. Whether any per-source tuning was supplied. `true` warrants a look: Fusion's value is Microsoft's correlation across sources, and disabling a source or trimming its allowed severities removes signal from that correlation without recording anywhere that incidents were lost."
}

output "disabled_source_signal_names" {
  value       = [for s in var.source_signals : s.name if try(s.enabled, true) == false]
  description = "Derived. Source signals explicitly turned off. This is the narrowest, most consequential list in the module's outputs — each entry is a class of evidence the multi-stage detection no longer sees."
}

output "the_rule_name_is_a_fixed_constant_and_this_module_keeps_it_that_way" {
  description = "Always true, and it is a provider-5.0 migration fact rather than a preference. On the pinned 4.x line azurerm_sentinel_alert_rule_fusion carries a deprecated, optional, force-new `name` argument defaulting to BuiltInFusion; in 5.0 the argument is REMOVED and the name becomes that constant unconditionally. So a Fusion rule created with a CUSTOM name on 4.x acquires a different name - and a different Resource ID - after a provider upgrade alone, with no configuration change. This module deliberately exposes no `name` variable, so the rule always takes BuiltInFusion and is already 5.0-safe on this point. The attribute itself is not emitted, because emitting a deprecated field invites a caller to depend on it."
  value       = true
}

output "only_one_fusion_rule_can_exist_per_workspace" {
  description = "Always true, and it follows from the fixed name. Because the rule's ARM name is the constant BuiltInFusion, a second azurerm_sentinel_alert_rule_fusion pointed at the same workspace collides with the first rather than creating a companion rule. Fusion is one detection per workspace, tuned through its source signals - not a family of rules to instantiate several times."
  value       = true
}

output "template_guid_is_not_validated_against_the_workspace" {
  description = "Always true. The provider checks that alert_rule_template_guid is a well-formed UUID and nothing more - it does not confirm the template exists, that it is a FUSION template, or that it is available in this workspace. A wrong-but-well-formed GUID plans cleanly and fails at apply as a template-not-found error, which reads like a permissions or onboarding problem."
  value       = true
}

output "requires_the_workspace_to_be_sentinel_onboarded" {
  description = "Always true, and enforced by nothing offline. Microsoft Sentinel must already be enabled on the Log Analytics workspace before any alert rule can be created. Neither validate nor plan can see whether it is; the apply fails, and the message points at the rule rather than at the missing onboarding."
  value       = true
}

output "detection_logic_is_microsoft_authored" {
  description = "Always true, and the reason this resource has so few arguments. Fusion correlates signals across products to surface multi-stage attacks, and the correlation logic is Microsoft's - you supply no query, no threshold and no schedule. What this module controls is whether the detection runs and which SOURCE SIGNALS feed it; everything else is the template's. Tuning here means narrowing what Microsoft's model sees, not changing how it reasons."
  value       = true
}

# --- Service lifecycle -----------------------------------------------------------------------------

output "management_moves_to_the_defender_portal" {
  value       = true
  description = "Always true, and a transition-planning fact rather than a Terraform one. Microsoft states that after March 31, 2027 Microsoft Sentinel will no longer be supported in the Azure portal and will be available only in the Microsoft Defender portal, and that customers using Microsoft Sentinel in the Azure portal will be redirected to the Defender portal; since July 2025 many new customers are onboarded and redirected there automatically. This changes the management EXPERIENCE, not the resources: azurerm_sentinel_* are ARM resources and Terraform talks to ARM rather than to a portal, so the resources this module manages continue to exist and stay manageable from code. What does change is everything that assumes the Azure portal - runbooks, screenshots, analyst training, and any procedure that ends in a human clicking through Sentinel in the Azure portal. Emitted as a constant because the date is invisible in state, is inferable from nothing else this module emits, and needs planning long before it arrives."
}
