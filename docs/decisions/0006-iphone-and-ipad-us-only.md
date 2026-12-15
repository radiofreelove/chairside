# 0006: iPhone and iPad, United States only

- Status: accepted
- Date: 2026-12-15

## Context

The owner chose to support iPhone and iPad and to distribute in the United States only. Many readers use an iPad in the infusion chair. Distributing in the European Union requires a public trader declaration on the store page.

## Decision

Ship one universal app for iPhone and iPad, minimum iOS 17.0, available only on the United States App Store. No Android, desktop or web build of the reader app.

## Consequences

- Layout and overflow tests cover iPad sizes, and screenshots are captured for both device families.
- No trader declaration is needed while distribution stays in the United States.
- `tools/repo_check` rejects Android, desktop and Firebase project files.

## Alternatives considered

- iPhone only: less work, but leaves out a common way people read in the chair.
- Worldwide: more readers, but adds the trader declaration and more regulatory review.
