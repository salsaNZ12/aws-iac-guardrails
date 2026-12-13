package main

import rego.v1

fake_resource(address, tags) := {
	"address": address,
	"mode": "managed",
	"change": {"after": {"tags_all": tags}, "after_unknown": {}},
}

test_missing_owner_is_denied if {
	result := deny with input as {"resource_changes": [fake_resource("aws_s3_bucket.a", {"Name": "a"})]}
	count(result) == 1
}

test_empty_owner_is_denied if {
	result := deny with input as {"resource_changes": [fake_resource("aws_s3_bucket.a", {"Owner": "  "})]}
	count(result) == 1
}

test_null_tags_are_denied if {
	result := deny with input as {"resource_changes": [fake_resource("aws_s3_bucket.a", null)]}
	count(result) == 1
}

test_owner_present_is_allowed if {
	result := deny with input as {"resource_changes": [fake_resource("aws_s3_bucket.a", {"Owner": "platform-team"})]}
	count(result) == 0
}

test_resource_without_tags_attribute_is_ignored if {
	result := deny with input as {"resource_changes": [{
		"address": "aws_route_table_association.a",
		"mode": "managed",
		"change": {"after": {"subnet_id": "subnet-1"}, "after_unknown": {}},
	}]}
	count(result) == 0
}

test_deleted_resource_is_ignored if {
	result := deny with input as {"resource_changes": [{
		"address": "aws_s3_bucket.a",
		"mode": "managed",
		"change": {"after": null, "after_unknown": {}},
	}]}
	count(result) == 0
}

test_data_source_is_ignored if {
	result := deny with input as {"resource_changes": [{
		"address": "data.aws_region.current",
		"mode": "data",
		"change": {"after": {"tags_all": {}}, "after_unknown": {}},
	}]}
	count(result) == 0
}

# Shape of a real plan for a bucket with no tags and no default_tags: tags is null (known) and
# tags_all is unknown.
test_unknown_tags_all_with_no_tags_is_denied if {
	input_plan := {"resource_changes": [{
		"address": "aws_s3_bucket.untagged",
		"mode": "managed",
		"change": {"after": {"bucket": "x", "tags": null}, "after_unknown": {"tags_all": true}},
	}]}
	count(deny) == 1 with input as input_plan
	count(warn) == 0 with input as input_plan
}

test_unknown_tags_all_with_owner_in_tags_is_allowed if {
	input_plan := {"resource_changes": [{
		"address": "aws_s3_bucket.a",
		"mode": "managed",
		"change": {"after": {"tags": {"Owner": "platform-team"}}, "after_unknown": {"tags_all": true}},
	}]}
	count(deny) == 0 with input as input_plan
	count(warn) == 0 with input as input_plan
}

test_unknown_tags_all_with_tags_missing_owner_is_denied if {
	input_plan := {"resource_changes": [{
		"address": "aws_s3_bucket.a",
		"mode": "managed",
		"change": {"after": {"tags": {"Name": "a"}}, "after_unknown": {"tags_all": true}},
	}]}
	count(deny) == 1 with input as input_plan
}

test_fully_unknown_tags_only_warn if {
	input_plan := {"resource_changes": [{
		"address": "aws_s3_bucket.a",
		"mode": "managed",
		"change": {"after": {}, "after_unknown": {"tags_all": true, "tags": true}},
	}]}
	count(deny) == 0 with input as input_plan
	count(warn) == 1 with input as input_plan
}
