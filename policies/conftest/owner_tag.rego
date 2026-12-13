# Every resource in a Terraform plan that can carry tags must have a non-empty Owner tag.
#
# This runs on the JSON form of a plan (terraform show -json), where tags are already computed.
# That is why it is a Conftest rule and not a Checkov rule: Checkov reads the files, and cannot
# compute tags built with merge() inside a module.
#
# A resource is taggable when its planned state has a tags_all attribute (provider default_tags
# and the resource's own tags combined). Resources without it, such as route table associations,
# are ignored.
#
# When a resource has no tags at all and the provider has no default_tags, the AWS provider marks
# tags_all as unknown in the plan. That case must not pass: the configured "tags" attribute is
# checked instead. Only when "tags" itself is unknown too (it depends on values known after apply)
# is the result a warning.

package main

import rego.v1

# Resources that will exist after the plan is applied. Deleted resources have no "after".
managed contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	rc.change.after != null
}

deny contains msg if {
	some rc in managed
	tags := rc.change.after.tags_all
	not has_owner(tags)
	msg := sprintf("%s: the Owner tag is missing or empty", [rc.address])
}

# tags_all is unknown at plan time. Look at the tags written in the configuration instead.
# If they are known and have no Owner, nothing else can add one (default_tags would have made
# tags_all known), so this is a failure.
deny contains msg if {
	some rc in managed
	tags_all_unknown(rc)
	not tags_unknown(rc)
	not has_owner(object.get(rc.change.after, "tags", null))
	msg := sprintf("%s: the Owner tag is missing or empty", [rc.address])
}

# Both tags_all and tags depend on values only known after apply, so the rule cannot decide.
# That is a warning, not a failure.
warn contains msg if {
	some rc in managed
	tags_all_unknown(rc)
	tags_unknown(rc)
	msg := sprintf("%s: tags are not known at plan time, so the Owner tag could not be checked", [rc.address])
}

tags_all_unknown(rc) if rc.change.after_unknown.tags_all == true

tags_unknown(rc) if rc.change.after_unknown.tags == true

has_owner(tags) if {
	owner := tags.Owner
	is_string(owner)
	trim_space(owner) != ""
}
