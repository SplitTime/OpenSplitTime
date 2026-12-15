---
title: Queries
parent: The OpenSplitTime API
nav_order: 2
---

# Queries

## Querying the API

The OpenSplitTime API follows the JSON API standard, described in detail
at [jsonapi.org](https://jsonapi.org). You can query for a collection of
records using the pluralized model name, and if you have an individual record id, you can query for an individual
record.

## Standard Index Queries

The models available for index queries are:

1. Organizations

1. Courses

1. Event Groups

1. Events

1. People

Query any of these models by passing a GET request to the applicable endpoint and including your API key as a
bearer authorization in the request header. For example (you will need to replace `your.api.key` with
your own API Key):

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/event_groups
```

Records are returned in batches of 25. Links are included in the response header to obtain additional batches.

Remember that individual records are generally more useful and
**response times will generally be faster for individual record queries than for index queries**.

## Index Queries Scoped to a Parent Record

In addition to standard index queries, you may query for records scoped to an individual parent record. Currently, this feature is available
for Raw Times scoped to an event group.

Query for Raw Times by passing a GET request to the endpoint shown below and including your API key as a
bearer authorization in the request header:

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/event_groups/hardrock-100-2024/raw_times
```

Records are returned in batches of 25. Links are included in the response header to obtain additional batches.

## Standard Individual Record Queries

Individual records are generally more useful and response times will be much faster. You can query for an
individual record using its id.

Most records in OpenSplitTime have both a numeric id (the unique database id) and a "slug" or "friendly" id,
which is used in the URL for easy readability by humans. The OpenSplitTime API will respond to either the numeric
id or the slug. For example, the following two queries (remember to use your own API Key in place of
`your.api.key`):

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/events/5
```

or

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/events/hardrock-100-2013
```

will return exactly the same result.

## Inclusions

Most record queries will return relationships that include the type and id of related records. You can include
full data for these relationships using an `include` parameter in your query (remember to use your own
API Key in place of `your.api.key`):

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/events/5?include=efforts
```

## Special Queries

The OpenSplitTime API supports some additional queries that go beyond standard RESTful endpoints. In particular,
you can query for an event with all of its efforts and related split times in this manner:

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/events/5/spread
```

The response is not a standard JSON API response, but rather a more compact version that includes all
time data for the event. Time data can be returned in three formats: elapsed, absolute, and segment. The format
is determined by the `displayStyle` parameter. If no `displayStyle` parameter is passed,
results will be returned with absolute times.

For example, to obtain event time data with elapsed times, the request would look like this:

```bash
$ curl -H "Authorization: bearer your.api.key" \
  https://www.opensplittime.org/api/v1/events/5/spread?displayStyle=elapsed
```

## Improving Performance

The more data you request, the longer the response time is likely to be, particularly when many child records are
included in your response. Smaller, targeted requests will naturally be faster. Always use an individual record
query instead of an index query when you know the id of the record for which you are querying.

The OpenSplitTime API also supports the `filter` and `fields` limiters per
the [JSON API standard](https://jsonapi.org). Please be judicious in your use,
and **limit the records and fields you request to data that is needed for your project**. This will
reduce the load on the OpenSplitTime servers and result in faster response times for your project.

## Posting Raw Times

You can post raw time data in real time to your events using the OpenSplitTime API. This is how OST Remote communicates time data to
OpenSplitTime. To post raw times in bulk, you will need to post to the endpoint
`/api/v1/event_groups/:id/import`.

## Raw Time Data Format

The body of your POST should look something like this:

```json
{
  "data": [
    {
      "type": "raw_time",
      "attributes": {
        "source": "my-source-device-with-unique-id",
        "sub_split_kind": "in",
        "with_pacer": "false",
        "entered_time": "2023-08-09 09:16:01-6:00",
        "split_name": "Telluride",
        "bib_number": "4",
        "stopped_here": "false"
      }
    },
    {
      "type": "raw_time",
      "attributes": {
        "source": "my-source-device-with-unique-id",
        "sub_split_kind": "out",
        "with_pacer": "false",
        "entered_time": "2023-08-09 09:16:06-6:00",
        "split_name": "Telluride",
        "bib_number": "4",
        "stopped_here": "false"
      }
    },
    {
      "type": "raw_time",
      "attributes": {
        "source": "my-source-device-with-unique-id",
        "sub_split_kind": "in",
        "with_pacer": "false",
        "entered_time": "2023-08-09 09:16:16-6:00",
        "split_name": "Telluride",
        "bib_number": "1",
        "stopped_here": "false"
      }
    }
  ],
  "data_format": "jsonapi_batch",
  "unique_key": ["source", "bib_number", "split_name", "bitkey", "entered_time"],
  "limited_response": "true"
}
```

## Attributes

The `data_format` field must be set to `"jsonapi_batch"`.

The `unique_key` field is optional but strongly recommended. It is an array of attribute names that together identify
a raw time. When it is present, OpenSplitTime looks for an existing raw time in the Event Group with the same values
for those attributes before saving, so posting the same raw time twice does not create a duplicate. See
[Safe Retries with unique_key](#safe-retries-with-unique_key) below.

The `limited_response` field is optional. If set to `"true"`, the response
will include no body. Otherwise, the response will include a body with the posted Raw Time records.

For the attributes, the following rules apply:

| Field | Required? | Notes |
|-------|-----------|-------|
| `source` | Yes | Must be a string. Highly recommended that this be unique to the device posting the data as this will help you diagnose any data issues. |
| `sub_split_kind` | Yes | Must be one of `"in"` or `"out"`. If the split is set to record only "In" times, then this must always be `"in"`. |
| `with_pacer` | No | Must be one of `"true"` or `"false"`. |
| `entered_time` | Yes | Must be a string in the format `"YYYY-MM-DD HH:MM:SS-6:00"`. The time zone offset must be included in the format `"+HH:MM"` or `"-HH:MM"`. |
| `split_name` | Yes | Must be a string. Must exactly match the name of a split that is used in the Event Group. |
| `bib_number` | Yes | Must be a string. This should match the bib number of an existing participant in the Event Group, but any number will be accepted. May include only digits 0-9 or `"*"`. |
| `stopped_here` | No | Must be one of `"true"` or `"false"`. |

## Safe Retries with unique_key

Connections drop, and a device often cannot tell whether a batch it sent was received. Posting with a `unique_key`
makes it safe to send that batch again.

For raw times, we recommend this `unique_key`:

```json
"unique_key": ["source", "bib_number", "split_name", "bitkey", "entered_time"]
```

The Event Group is always added to the key, so a lookup never matches raw times in another Event Group.

The lookup runs against the columns OpenSplitTime stores, not against the attributes you post. Use `bitkey` in the
key, not `sub_split_kind`: OpenSplitTime converts `sub_split_kind` into a stored `bitkey` when it saves the raw time,
so `bitkey` is the column the lookup can match. You still send `sub_split_kind` in each record's attributes, as shown
above. If any attribute named in the key is missing or blank on a record, that record is saved as a new raw time.

When you resend a batch, each raw time in it is handled like this:

- **No stored raw time matches the key.** OpenSplitTime saves it as a new raw time.
- **A stored raw time matches the key, and every other posted attribute is the same.** OpenSplitTime does nothing
  with it. It is not saved again and is not processed again, and it does not appear in the response body.
- **A stored raw time matches the key, but another posted attribute differs** (for example, `stopped_here` or
  `with_pacer`). OpenSplitTime overwrites the stored raw time with the posted values and processes it again, as if it
  were new. This overwrites any edits made in OpenSplitTime to the fields included in your payload.

Because of that last case, when you retry, resend the original batch exactly as you first sent it. Do not rebuild it
from your device's current data. A rebuilt batch can differ from the original in small ways, such as a corrected
flag or a time in a different format. If a field outside the key differs, the stored raw time is overwritten, which
can undo corrections made in OpenSplitTime. If a field in the key differs, such as an `entered_time` with a different
format, no stored raw time matches and a duplicate is created.

Without a `unique_key`, every post creates new raw times, and resending a batch creates duplicates.

