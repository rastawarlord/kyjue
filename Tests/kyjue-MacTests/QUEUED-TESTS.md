# Queued tests

Owner decision (2026-12-06): these tests are written now and queued for the next testing schedule. They are not run yet.

| Test name | File | Status |
|---|---|---|
| testArchivedItemIsHiddenFromTheVisibleListEvenWhenShowingOBEAndCanceledIsTurnedOn | ArchiveVisibilityTests.swift | queued, not run |
| testOBEItemIsHiddenWhenShowingOBEAndCanceledIsTurnedOffEvenInAnActiveSprint | ArchiveVisibilityTests.swift | queued, not run |
| testOBEItemIsShownOnlyWhenShowingOBEAndCanceledIsOnAndItsSprintIsActive | ArchiveVisibilityTests.swift | queued, not run |
| testOBEItemWithNoSprintStaysHiddenWhenShowingOBEAndCanceledIsTurnedOn | ArchiveVisibilityTests.swift | queued, not run |
| testCanceledItemInClosedSprintStaysHiddenWhenShowingOBEAndCanceledIsTurnedOn | ArchiveVisibilityTests.swift | queued, not run |
| testExpiryIsProgramIncrementEndWhenThePIEndsBeforeSprintCloseAddedToNinetyDays | ArchiveRetentionTests.swift | queued, not run |
| testExpiryIsSprintCloseAddedToNinetyDaysWhenItComesBeforeTheProgramIncrementEnd | ArchiveRetentionTests.swift | queued, not run |
| testExpiryUsesClosedAtInsteadOfEndDateWhenTheSprintHasBeenClosed | ArchiveRetentionTests.swift | queued, not run |
| testExpiryFallsBackToSprintEndDateWhenTheSprintHasNoClosedAtDate | ArchiveRetentionTests.swift | queued, not run |
| testArchivedItemWithNoSprintNeverExpiresEvenFarInTheFuture | ArchiveRetentionTests.swift | queued, not run |
| testIsExpiredIsFalseOneSecondBeforeTheExpiryDate | ArchiveRetentionTests.swift | queued, not run |
| testIsExpiredIsTrueExactlyOnTheExpiryDate | ArchiveRetentionTests.swift | queued, not run |
| testSprintProgressLeavesOutOBEAndCanceledItemsFromBothDoneAndTotal | SprintProgressRuleTests.swift | queued, not run |
| testSprintProgressStillCountsArchivedDoneItems | SprintProgressRuleTests.swift | queued, not run |
| testSprintProgressIsZeroOutOfZeroWhenTheSprintHoldsOnlyOBEAndCanceledItems | SprintProgressRuleTests.swift | queued, not run |
| testExpiredArchivedItemIsSkippedOnRestoreAndReportedInTheSummary | BackupRestoreSkipTests.swift | queued, not run (depends on the restore change in BackupService.swift) |

Notes for the run:
- BackupRestoreSkipTests asserts the summary contains the word "expired". The exact wording and any new report field come from the restore change, which another agent is writing. Check the wording against that change before the first run.
- BackupRestoreSkipTests uses the real clock for expiry, because `BackupService.restore` has no `now` parameter. The expired item's sprint closed on 1 Jan 2025, so it stays expired for any later run date.
