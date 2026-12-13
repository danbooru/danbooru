## What to look for: correctness and performance

For each unit of change, ask what inputs and states now give wrong results, errors, or slow pages, on every path that reaches it.

- **Missing data:** nil values, deleted or missing records (users, posts, uploaders), empty tables, associations that may not exist.
- **Params and input:** params given as arrays or hashes (`?id[]=1`, `?id[x]=1`), empty and huge input, Unicode, invalid encodings, malformed values that should be a 4xx but cause a 500.
- **Logic:** wrong conditions, off-by-one ranges, wrong defaults, behavior that changed for callers the change didn't consider, error paths that crash or hide the original error.
- **Concurrency and data integrity:** read-modify-write without a lock, counts and derived flags not updated on every path (delete, undelete, bulk updates), validations that block saving old records.
- **Deploys:** code that uses a column or table before its migration runs, jobs whose arguments changed, old and new code running side by side.
- **Performance:** N+1 queries; slow or unindexed queries on large tables (posts, users, tags, versions, comments); work that grows with user input; slow work (HTTP requests, file processing, large updates) during a web request or inside a transaction; timeouts removed or lengthened.
