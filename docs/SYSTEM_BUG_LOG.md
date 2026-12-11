# System Bug Log

Track discovered system defects during execution.

| Bug ID | Severity | Test Case ID | Module | Steps to Reproduce | Expected | Actual | Status | Owner | Notes |
|---|---|---|---|---|---|---|---|---|---|
| BUG-001 | High | ST-021 | Login / Auth | Login with ID pattern matching multiple DB rows | Show safe invalid-credentials message | Raw Postgrest duplicate/no row error exposed | Closed | Dev | Fixed by secure single-row guard + sanitized message |
| BUG-002 | High | ST-022 | Manual Grades | Save grade payload where DB integer columns receive decimal string `0.0` | Save succeeds with valid typing | Postgres `22P02` invalid integer syntax | Closed | Dev | Fixed by DB-safe int normalization before upsert |
| BUG-003 | Medium | ST-023/ST-024 | Manual Attendance / Manual Grades UX | Select one student and submit | Submit should be possible without scrolling bottom | Submit only at page bottom | Closed | Dev | Fixed via quick floating submit button in both screens |

## Severity Guide
- Critical: blocks release / core flow broken
- High: major feature broken with workaround limited
- Medium: partial impact with workaround
- Low: minor issue, cosmetic/non-blocking

## Status Guide
- Open
- In Progress
- Fixed
- Retest
- Closed
