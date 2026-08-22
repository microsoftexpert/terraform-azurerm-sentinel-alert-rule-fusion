# SCOPE — terraform-azurerm-sentinel-alert-rule-fusion

## Design intent

A Sentinel Fusion alert rule — Microsoft's multi-stage attack detection, which correlates
low-fidelity signals from many sources into a single high-confidence incident.

You do not write the correlation logic: the template is the detection, and this resource enables it
and optionally narrows which source signals feed it. Narrowing is a reduction in coverage, so the
module's default is to supply no source tuning at all.

## In scope

- `azurerm_sentinel_alert_rule_fusion` — a single resource named `this`.

## Out of scope / consumed by id

- **The Log Analytics workspace and its Sentinel onboarding.** Separate modules; consumed by ID.
- **Other rule types.** Each Sentinel rule kind is its own resource, and choosing between them is a
  design decision rather than a configuration one — see the family diagram in the README.
- **Automation and response.** What happens when an incident is created — assignment, tagging,
  playbook execution — belongs to `azurerm_sentinel_automation_rule`, a separate resource.
- **RBAC role assignments.** Compose `terraform-azurerm-role-assignments` at the workspace's scope.

## Consumes

| Input | Type | Source |
|---|---|---|
| `log_analytics_workspace_id` | `string` | the Sentinel onboarding module → **`workspace_id`** |
| `alert_rule_template_guid` | `string` | the Fusion template in the workspace's gallery |
| `source_signals` | `list(object)` | caller — **optional, and every entry narrows the correlation** |

> ⚠️ **The onboarding module is a hard prerequisite, and the wiring matters.** Take
> `log_analytics_workspace_id` from its `workspace_id` output rather than from the workspace
> module's `id`: both carry the same value, but the former creates the dependency edge that makes
> Terraform onboard Sentinel before creating rules. The provider's own examples chain it that way.

## 🔑 Required Azure RBAC Roles / Permissions

| Operation | Role | Scope |
|---|---|---|
| Creating, updating or deleting an analytics rule | **Microsoft Sentinel Contributor** | the resource group containing the Log Analytics workspace, or the workspace |
| Reading rules and their results | **Microsoft Sentinel Reader** | the same scope |
| Onboarding the workspace in the first place | **Microsoft Sentinel Contributor** plus **Log Analytics Contributor** | the workspace |

`Contributor` or `Owner` at the same scope also work, and are broader than needed.

> ℹ️ Microsoft Sentinel's roles are workspace-scoped, so the resource group holding the Log
> Analytics workspace is the natural RBAC boundary for a detection estate. A team that may write
> detections can write all of them — the service has no per-rule permission.

## Azure Prerequisites

- The Log Analytics workspace **already onboarded to Microsoft Sentinel** — the
  `terraform-azurerm-sentinel-log-analytics-workspace-onboarding` module. Nothing in this family
  works without it, and wiring this module's `log_analytics_workspace_id` from that module's
  `workspace_id` output is what makes Terraform order the two correctly.
- **Workspace retention long enough for the detection to be meaningful.** A rule that looks back
  further than the workspace retains data finds nothing, and nothing reports the mismatch.

## Emits

| Output | Description | Kind |
|---|---|---|
| `id` | The Resource ID of the Fusion alert rule | Passthrough |
| `log_analytics_workspace_id` | The workspace the rule belongs to | Passthrough |
| `alert_rule_template_guid` | The Fusion template this rule instantiates | Passthrough |
| `enabled` | Whether the rule is enabled | Passthrough |
| `is_active` | Derived, and the one to assert on: whether this Fusion detection will actually fire | Derived |
| `source_signal_names` | The Fusion source signals this rule tunes explicitly, in order | Derived |
| `tunes_source_signals` | Derived | Passthrough |
| `disabled_source_signal_names` | Derived | Derived |
| `management_moves_to_the_defender_portal` | Always true - Sentinel's Azure portal experience retires 2027-03-31 and moves to the Microsoft Defender portal; the ARM resources are unaffected | Constant |

> There is deliberately no `name` output — see *Provider gotchas*.

> No secret is accepted and none is emitted. Nothing in this family takes a credential.

## The risk this module actually carries

A detection module inverts this suite's usual secure-default reasoning. Elsewhere the danger is a
resource left open; here it is a **rule that exists and does not fire**. That state passes a review
asking "is the detection configured?" and fails one asking "does it work?", and the two are
indistinguishable from a resource listing.

So the module's defaults lean toward the rule being active, and every setting that can silence it is
emitted as a derived output rather than left to be inferred from the inputs.

## Provider gotchas

- 🔴 **`name` is DEPRECATED on this resource and removed in provider v5.0.** The schema flags it,
  and merely reading the attribute back raises a deprecation warning at `terraform validate`. This
  module therefore neither accepts nor emits it.
- **The ARM API version for this resource is a PREVIEW version** (`2023-12-01-preview` at the time of
  authoring), which is worth knowing before depending on its stability.
- **`source` and `sub_type` names come from the Fusion template**, not from a fixed list, and are
  left unvalidated for that reason — the set grows as Microsoft adds detections.
- **`sub_type.severities_allowed` is required and must be non-empty.** Trimming it removes signal
  from the correlation, and excluding `Low` and `Informational` can remove exactly the weak evidence
  Fusion existed to combine.
- **Force-new:** `log_analytics_workspace_id`, `alert_rule_template_guid`.
- **No `tags`.** Tag the workspace.
- **The ARM API provider is `Microsoft.SecurityInsights`.** Behaviour that surprises you is usually explained
  by the underlying API version rather than the Terraform schema.
- **`lifecycle` is not valid inside a `module` block**, so a caller cannot add `ignore_changes` or
  `prevent_destroy`.
- 📅 **Azure portal retirement - March 31, 2027.** Microsoft states that after that date Microsoft Sentinel
  will no longer be supported in the Azure portal and will be available only in the Microsoft Defender
  portal, with Azure portal users redirected there; since July 2025 many new customers are onboarded and
  redirected automatically. This changes the management experience, not the resources: these are ARM
  resources and Terraform talks to ARM, so what this module manages continues to exist and stays manageable
  from code. `management_moves_to_the_defender_portal` is emitted so the date reaches a plan.

## Design decisions

- **The deprecated `name` is removed from the module's surface rather than passed through.** A field
  that disappears at the next major version is a migration handed to every caller, and the service
  names the rule perfectly well without it. Import still works: the ARM name is part of the Resource
  ID either way. This is the one place in the batch where the module deliberately offers *less* than
  the pinned schema allows.
- **`source_signals` defaults to empty, and the documentation frames every entry as a coverage
  reduction.** For most resources an empty optional collection is simply a default; here it is the
  recommended state, and saying so is the difference between a caller tuning deliberately and tuning
  because the field exists.
- **`disabled_source_signal_names` is emitted separately** from the general list. It is the narrowest
  and most consequential thing this module can express — each entry is a class of evidence the
  multi-stage detection no longer sees.
- **Signal names are unvalidated and the reason is stated**, rather than approximated with an enum
  that would rot.
- Per this module suite's single-primary-resource convention, the resource is named `this`.
- **`log_analytics_workspace_id` is shape-validated against the ARM Resource ID form**, and a bare
  GUID is rejected. `azurerm_log_analytics_workspace` exports both an `id` and an attribute
  literally named `workspace_id`, and the latter is the customer GUID — a field named the same as
  the thing you must not pass is worth one validation.
- **Where a value set belongs to the service rather than the schema, it is left unvalidated** and
  the reason is stated. MITRE technique IDs and anomaly setting names both grow over time, so an
  enum would eventually reject valid current input.
