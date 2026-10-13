# Make native model tests runnable from Linux through the Mac lane

Planned at `9423e08` on 2026-10-13. Status: QUEUED behind the completed NAS Player then Hikaya waves.
Executor: GPT-6.1 Sol xhigh on Luna. Independent final reviewer: task 005, from the other model family.
Dependencies: None; full green suite depends on task 001.

## Current state

The scheme currently lists only AthkarUITests. There is no app-unit-test target for persistence models, CoreLocation or notification-adapter races. Linux core execution depends on a manually edited PATH and shared scratch path. The newly added Mac runner already owns the shared lane and isolated output.

## Goal

Add an AthkarTests unit target with @testable access to the app and a working scheme entry. Provide narrow reusable test support, including in-memory database/content loading without changing Release behavior. Add a bounded Linux core runner with per-worktree scratch paths and no machine-wide cleanup. Preserve resource ownership and physical-device/publisher gates.

## Scope

ios/project.yml; new ios/AthkarTests/NativeTestSupport.swift and TestInfrastructureTests.swift; AppModel.swift existing database/content initializer access level only; tools/test-native-core.sh; tools/ios-mac-run.sh small testing-only additions; docs/agents/ios-linux.md; README testing section.

Do not edit religious text, content pack versions, PWA behavior, golden fixtures, Apple identity/authentication, or features gated after Slice 4. This task fixes existing implementation or its approved deck workflow. No App Store Connect, TestFlight, bundle ID reservation, authentication migration or new fleet credentials.

## Steps

Inspect the project and existing test hooks first. Add an XCTest app-unit-test target and a meaningful infrastructure smoke test loading the actual bundled content into an isolated in-memory database. Make the existing AppModel(database:content:today:) initializer internal for @testable use if needed; keep the product entry point unchanged and do not refactor other model sources. Add Linux wrapper selecting installed Swift without installing packages or assuming HOME is a scratch variable. Runner supports --filter arguments and at most four jobs, with per-worktree scratch. Document app-unit-test and core commands, expected Swift Testing output, and baseline four history failures until task001 lands. Return the infrastructure commit first so other workers can rebase and add tests. Validate Mac runner fail-closed lock/simulator constraints and make only necessary corrections.

Before editing, read AGENTS.md, NATIVE_APP_PLAN.md and the relevant existing tests. Compare the scoped files against the planned commit. If scope must expand, report the exact reason to the coordinator before editing overlapping files. Use the smallest necessary seams; avoid broad refactors and dependencies.

## Verification

bash -n and shellcheck both scripts; Linux wrapper core filtered suite then full suite after001; tools/ios-mac-run.sh test AthkarTests/TestInfrastructureTests and LaunchTests. Unit target must really execute assertions, not report zero tests.

Run `git diff --check`. Content checks are `node tools/content-validate.mjs` and `node tools/content-export-pwa.mjs --check --ruqyah /home/t1nk33r/Projects/ruqyah-al-qareen/content.js` on Luna. Workers lacking the sibling checkout must state that and let the coordinator run the check. Core tests use Swift 6.4 and a unique scratch directory with at most four jobs. App tests run on the Mac only when the coordinator grants its shared lane; remote workers return source bundles for coordinator execution and never receive credentials.

## Delivery

Use the assigned isolated worktree and branch. Commit source and tests after verification. Return a git bundle plus structured result with commit SHA, changed files, exact checks/results, skipped checks, owned processes and released locks. Do not push/merge, change main, remove worktrees or settle your own thread. The coordinator integrates serially after independent review. Do not update PROJECT_MAP.md or other tasks' plan files; coordinator owns those.

Stop and report if the selected model differs from the assigned family/effort, the predecessor gate is not released, a needed lane is busy, an out-of-scope product decision is required, or a shared resource has another owner. Never kill processes by name, stop shared daemons, shut down all simulators or remove another owner's lock. Preserve Eris on CPA and do not launch workers there or on Terra. Only stop PIDs/process groups started for this task.

## Done criteria

The stated goal is covered by meaningful regressions; relevant existing tests pass; no unintended product/content changes; all source committed in the assigned worktree; verification evidence matches the commit; no owned tests/dev servers/lane locks remain running. Final completion additionally requires the opposite-family review and serial merge by the coordinator.

