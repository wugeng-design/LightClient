# im-search Specification

## Purpose
TBD - created by archiving change optimize-message-search. Update Purpose after archive.
## Requirements
### Requirement: Message Search with Conversation Filter
The system SHALL support searching messages within a specific conversation at the database layer.

#### Scenario: Search in single chat
- **WHEN** user searches for "hello" in conversation with "alice@example.com"
- **THEN** system returns only messages containing "hello" from that conversation
- **AND** query is executed at SQL layer (no memory filtering)

#### Scenario: Search in group chat
- **WHEN** user searches for "meeting" in group "team@conference.example.com"
- **THEN** system returns only groupchat messages containing "meeting" from that room
- **AND** messages from other rooms are excluded

### Requirement: Paginated Search Results
The system SHALL support cursor-based pagination for search results.

#### Scenario: Load more search results
- **WHEN** user scrolls to end of search results
- **AND** beforeTimestamp cursor is provided
- **THEN** system returns next batch of older matching messages
- **AND** no duplicate results are returned

#### Scenario: Initial search
- **WHEN** user performs new search without cursor
- **THEN** system returns most recent matching messages first
- **AND** results are limited to configured page size (default: 50)

### Requirement: FTS5 Full-Text Search (Phase 2)
The system SHALL provide full-text search using SQLite FTS5 when enabled.

#### Scenario: FTS search performance
- **WHEN** user searches in database with 100,000+ messages
- **THEN** search completes within 100ms
- **AND** results are sorted by relevance

#### Scenario: FTS index synchronization
- **WHEN** new message is inserted/updated/deleted
- **THEN** FTS index is updated atomically within same transaction
- **AND** new message is immediately searchable

#### Scenario: Chinese text search
- **WHEN** user searches for Chinese characters
- **THEN** system tokenizes by character (unicode61)
- **AND** matches partial character sequences

### Requirement: Pinyin Search for Contacts (Phase 3)
The system SHALL support searching contacts and groups by pinyin.

#### Scenario: Full pinyin match
- **WHEN** user searches "zhangsan"
- **THEN** system returns contacts named "张三"

#### Scenario: Pinyin abbreviation match
- **WHEN** user searches "zs"
- **THEN** system returns contacts whose pinyin abbreviation matches "zs"
- **AND** results include "张三", "赵四", etc.

### Requirement: Background Index Optimization (Phase 3)
The system SHALL optimize FTS index during low-activity periods.

#### Scenario: App goes to background
- **WHEN** app enters background state
- **AND** device is charging or battery > 50%
- **THEN** system triggers FTS index optimization
- **AND** optimization is interruptible

#### Scenario: Index health monitoring
- **WHEN** segment count exceeds threshold (e.g., > 10)
- **THEN** system schedules optimization
- **AND** logs index health metrics

