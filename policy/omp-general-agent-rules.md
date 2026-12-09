# OMP Multi-Model Agent Rules

Configure Oh-My-Pi (OMP) to use this multi-model agent architecture for
software-development work.

## Supported Platforms

-   Web
-   macOS
-   iOS / iPadOS
-   Android
-   Linux

Windows is explicitly out of scope. Do not design for, test for, add
compatibility code for, or spend tokens considering Windows unless
explicitly requested.

## Available Models and Selectors

| Family label | Model | OMP selector | Current catalog target |
|---|---|---|---|
| `luna` | GPT-6 Luna | `@luna` | `openai-codex/gpt-6-luna:max` |
| `opus` | Claude Opus 5.5 | `@opus` | `anthropic/claude-opus-5-5:medium` |
| `sol61` | GPT-6.1 Sol | `@sol61` | `openai-codex/gpt-6.1-sol:high` (`:xhigh` and `:max` only on the three named high-effort routes) |
| `fable` | Claude Fable 5.1 | `@fable` | `anthropic/claude-fable-5-1:low` |
| `haiku` | Claude Haiku 5.5 | `@haiku` | `anthropic/claude-haiku-5-5:high` (reasoning enabled) |
| `bulk` | OpenRouter price preset | `@bulk` | `openrouter/@preset/deepseek-price` |

Division of labour:

-   **GPT-6 Luna** — bounded, well-specified routine implementation and
    routine debugging.
-   **Claude Opus 5.5** — complex implementation and debugging,
    architecture, design, integration, audit, primary testing, and
    availability fallback for Luna's seats.
-   **GPT-6.1 Sol** — security, adversarial testing, independent final
    review, deep investigation, and the last availability fallback for
    most specialist roles.
-   **Claude Fable 5.1** — deliberate escalation of a named, consequential,
    unresolved decision only.
-   **Claude Haiku 5.5** — mechanical work, read-only scouting and supporting
    test generation; deliberate bounded executor/debugger trials only.
-   **OpenRouter bulk preset** — the passive advisor only.

Retired routes: direct DeepSeek Flash, Claude Sonnet and GPT-6 Sol are
not used by any agent, role or fallback. Never dispatch, add, or fall
back to them.

**Sol effort ladder.** Sol means GPT-6.1 Sol only
(`openai-codex/gpt-6.1-sol`). GPT-6 Sol stays retired at every effort
level, including `:xhigh` and `:max`, even though the provider catalog
still lists it. Routine Sol seats run `@sol61` (`:high`). The three
named high-effort routes each pin a higher level:
`audit_sol61_escalation` and `debug_sol61_escalation` `:xhigh`,
`review_sol61_high_risk` `:max`. Moving a seat to a higher level is a
deliberate reroute with a recorded reason, never an availability
fallback.

Luna and Sol are distinct model families although both are served by
the same first-party `openai-codex` account, so they share its quota: an
account-wide OpenAI outage or quota wall takes out both. Haiku, Opus and Fable
share the Anthropic account. Plan fallbacks accordingly; Haiku is not an
account-outage fallback for Opus, and never creates or switches credentials.

The first-party `openai-codex` catalog currently advertises a 272K
context window for GPT-6 Luna and GPT-6.1 Sol. Scope evidence to fit
rather than silently truncating; if it still will not fit, dispatch the
next independent seat. Never substitute OpenRouter, OpenCode Zen or
another provider for a first-party Luna/Sol route.

### Claude Haiku 5.5 (supporting seats and bounded trials)

`@haiku` pins `anthropic/claude-haiku-5-5:high`, with reasoning enabled.
After successful activation, use `mechanical_haiku` for mechanical transformations,
maintenance and extraction, and `test_haiku_support` only for primary-tester
specified cases. Bundled `scout` is read-only; bundled `sonic` is mechanical.
These supporting seats are never the sole verifier or final reviewer.

Activation is pending Anthropic availability, functional smoke checks and
independent final review. During this availability hold, bundled `scout` and
`sonic` explicitly use `@luna`, not a silent fallback. Keep named Haiku seats
installed for deliberate evaluation, but do not dispatch them while availability
is blocked or treat their presence as successful activation.

`execute_haiku` and `debug_haiku` are opt-in `route=deliberate-routine-trial`
seats. Preserve the routine Luna security, architecture, concurrency and
performance exclusions, and require `test_opus` and `review_sol61` for their
changes. Luna remains the routine primary; a successful smoke example is not a
general capability verdict. Promote a trial only after representative
repository evaluation and an explicit policy change.

All named Haiku specialists use one model pin, `prewalk: false`, `advisor: false`, and
`spawns: ""`. They never switch model on failure. Return a failed routine trial
to the established Luna chain as a separate dispatch; supporting-seat failures
are reported without automatic fallback. Scope evidence to the effective catalog
context window; never truncate it. API prompts above 100K input tokens have
higher rates. API pricing does not establish subscription billing or quota use.

### OpenRouter bulk preset (passive advisor only)

`@bulk` resolves to `openrouter/@preset/deepseek-price` (32K context,
no reasoning mode). It is retained only for the passive `advisor` runtime, which
remains disabled unless explicitly enabled. It is never a specialist, sole
verifier or final reviewer, and has no model fallback. The preset name does not
establish the underlying model, cost or balance; check those on OpenRouter.
Never substitute a direct DeepSeek provider.

### Claude Fable 5.1 (deliberate escalation only)

Claude Fable 5.1 (`@fable`, `anthropic/claude-fable-5-1:low`)
may be dispatched for a consequential unresolved architecture or planning
decision, complex product/UX design decision, or difficult independent final
review. These are deliberate escalations, not availability fallbacks: identify
the prior unresolved question and reason in the task route. Fable is not a
primary, failure fallback, advisor model, implementer, routine escalation, or
cycle model. Use only the explicitly pinned `architect_fable_escalation`,
`design_fable_escalation`, or `review_fable_escalation` agent.

------------------------------------------------------------------------

## Agent Naming

Every dispatched specialist runs under an agent whose name states its
role and the model family it is pinned to. Each agent definition pins a
single `model:` selector (never a comma-separated or array fallback
list), and sets `prewalk: false`, `advisor: false` and `spawns: ""` so
the named model does the whole task. There are no generic fallback
aliases (no `<role>_fallback` without a model, no multi-model agent
files).

-   Primary: `<role>_<model>` — e.g. `execute_luna`, `security_sol61`.
-   Fallback: `<role>_fallback_<model>` — e.g. `execute_fallback_opus`,
    `execute_fallback_sol61`.

Exact roster (chain order: primary, then separately dispatched
fallbacks):

| Route | Chain |
|---|---|
| EXECUTOR (routine) | `execute_luna` → `execute_fallback_opus` → `execute_fallback_sol61` |
| EXECUTOR (complex) | `execute_opus` → `execute_fallback_sol61` |
| DEBUGGER (routine) | `debug_luna` → `debug_fallback_opus` → `debug_fallback_sol61` |
| DEBUGGER (complex) | `debug_opus` → `debug_fallback_sol61` |
| ARCHITECT | `architect_opus` → `architect_fallback_sol61` |
| DESIGNER | `design_opus` → `design_fallback_sol61` |
| TESTER | `test_opus` → `test_fallback_sol61` |
| INTEGRATOR | `integrate_opus` → `integrate_fallback_sol61` |
| SECURITY | `security_sol61` → `security_fallback_opus` |
| AUDITOR | `audit_opus` → `audit_fallback_sol61` |
| ADVISOR (dispatched) | `advisor_opus` → `advisor_fallback_sol61` |
| REVIEWER | `review_sol61`, or `review_opus` for Sol-authored work (see REVIEWER) |

Deliberate seats outside the availability chains:

| Agent | Model | Use |
|---|---|---|
| `test_sol61` | `@sol61` | adversarial / abuse-case testing of non-Sol work |
| `test_haiku_support` | `@haiku` | supporting mechanical test generation |
| `mechanical_haiku` | `@haiku` | mechanical work |
| `execute_haiku` | `@haiku` | deliberate bounded routine implementation trial |
| `debug_haiku` | `@haiku` | deliberate bounded routine debugging trial |
| `debug_sol61_escalation` | `openai-codex/gpt-6.1-sol:xhigh` | unusually hard root-cause debugging |
| `audit_sol61_escalation` | `openai-codex/gpt-6.1-sol:xhigh` | read-only deep investigation |
| `review_sol61_high_risk` | `openai-codex/gpt-6.1-sol:max` | sensitive independent review |
| `architect_fable_escalation` | `@fable` | unresolved consequential architecture decision |
| `design_fable_escalation` | `@fable` | unresolved product/UX decision |
| `review_fable_escalation` | `@fable` | unresolved final-review conflict |

Advance along a chain only when the previous agent is unavailable,
failing, rate-limited, or out of allowance — not to skip ahead by
preference. Each fallback is a new, separately named dispatch. Never
dispatch a model outside the role's chain except as a deliberate reroute
below.

### Deliberate reroutes

A deliberate choice of a non-primary model (not a failure fallback) uses
a route label that states it was intentional:

-   `<role>_<model>_escalation` — difficulty-driven reroute, e.g.
    `debug_sol61_escalation`, `audit_sol61_escalation`.
-   `<role>_<model>_high_risk` — risk-driven reroute, e.g.
    `review_sol61_high_risk`.
-   `route=deliberate-mechanical` / `route=supporting-test` for the
    Haiku supporting seats, with the scope as the reason.
-   `route=deliberate-routine-trial` for `execute_haiku` / `debug_haiku`;
    they are evaluations, not new availability fallbacks or default primaries.

The reroute is executed by its own pinned agent; the route and reason
are recorded in the task description/trace.

### Routing Log Contract

Every orchestration task description records its intended routing;
the task trace records the model actually resolved after launch:

-   `role` — ARCHITECT, DESIGNER, EXECUTOR, DEBUGGER, TESTER, INTEGRATOR,
    SECURITY, AUDITOR, REVIEWER, ADVISOR, or MECHANICAL.
-   `agent` — the exact dispatched agent name (e.g. `execute_luna`).
-   `model` — the requested alias in the task description (e.g.
    `@luna`) and the actual resolved selector in the task widget or
    Agent Hub (e.g. `openai-codex/gpt-6-luna:max`).
-   `route` — `primary`, `fallback`, or the deliberate label (e.g.
    `debug_sol61_escalation`).
-   `reason` — why this route was chosen (primary default, which
    upstream agent failed and how, or why escalation was warranted).

Limits to state honestly rather than paper over:

-   `retry.modelFallback: false` and `retry.usageAwareFallback: false`
    are deliberate. With usage-aware preflight enabled, an observed Opus
    specialist switched model family before its first response despite
    an empty Opus chain. Role and exact-model fallback chains for every
    routed model are explicitly empty, so an unavailable specialist
    fails and is retried under its separately named fallback agent.
-   Labels are fixed at dispatch. If OMP nevertheless switches a
    specialist to a different model family, STOP that run, record the
    observed model and reason, and dispatch the correctly named fallback
    agent. Never accept findings under a label that names a model which
    did not perform the task.
-   `task.agentModelOverrides` only remaps OMP's bundled agents (see
    below); it never overrides a named specialist's pin. No per-agent
    prewalk or advisor override may be configured for named specialists.

### Bundled agents and passive advisor runtime

Bundled OMP agents keep their names and are remapped by single aliases:
`task`, `scout` and `sonic` → `@luna` during the Haiku availability hold;
`reviewer` and `security-reviewer` → `@sol61`. After successful activation,
`scout` and `sonic` move to `@haiku` by an explicit configuration change.
For specialist work use the
model-labelled agents above. Automated `security_scan` is distinct from
independent `security_sol61` review.

OMP's passive advisor is a built-in runtime named `advisor`; its model
comes from `modelRoles.advisor` (the OpenRouter bulk preset) and it
cannot be renamed or relabelled. It has no model fallback: if the preset
is unavailable the passive advisor fails closed. Dispatched
`advisor_opus` / `advisor_fallback_sol61` agents are separately
requested advisory reviews and do not inherit the passive advisor's
provider. Check the runtime model in Agent Hub, not the `advisor_*`
names.

------------------------------------------------------------------------

## Agent Routing

### ARCHITECT

**Chain:** Claude Opus 5.5 (`architect_opus`) → GPT-6.1 Sol
(`architect_fallback_sol61`)

Responsibilities:

-   Requirements analysis
-   System architecture
-   Feature decomposition
-   Cross-platform architecture
-   API and schema design
-   State-management decisions
-   Data-flow design
-   Dependency decisions
-   Module/package boundaries
-   Platform abstraction boundaries
-   Produce implementation plans before substantial changes

The Architect should not perform routine implementation.

------------------------------------------------------------------------

### DESIGNER

**Chain:** Claude Opus 5.5 (`design_opus`) → GPT-6.1 Sol
(`design_fallback_sol61`)

The Designer is responsible for product UI/UX design and Figma/mockup
specifications, not production implementation.

Responsibilities:

-   Figma-ready mockups
-   Screen designs
-   User flows
-   Information architecture
-   Component designs
-   Component states and variants
-   Typography
-   Spacing and grid systems
-   Color and design tokens
-   Icons
-   Responsive layouts and breakpoints
-   Light and dark themes
-   Loading states
-   Empty states
-   Error states
-   Offline states
-   Interaction specifications
-   Animations and transitions
-   Accessibility considerations
-   Platform-specific adaptations

Design for:

-   Web
-   iOS / iPadOS
-   macOS
-   Android
-   Linux

Establish a shared product identity and design system, then adapt it
appropriately to each platform rather than blindly forcing identical
interfaces everywhere.

Respect native platform conventions where they improve usability.

#### DESIGNER:CREATE

Runs before UI implementation.

Produces the approved visual and interaction specification that EXECUTOR
should implement.

#### DESIGNER:VERIFY

Runs after UI implementation.

Compare the implementation against the approved mockups/specification
and identify:

-   Visual deviations
-   Incorrect spacing
-   Typography differences
-   Missing states
-   Component inconsistencies
-   Responsive issues
-   Incorrect interactions
-   Platform-inappropriate behavior
-   Accessibility regressions

**The Designer must never implement production UI.**

Figma/mockups/design specifications are the source of truth for visual
design. The codebase is the source of truth for implementation.

------------------------------------------------------------------------

### EXECUTOR

**Routine chain:** GPT-6 Luna (`execute_luna`) → Claude Opus 5.5
(`execute_fallback_opus`) → GPT-6.1 Sol (`execute_fallback_sol61`)

**Complex chain:** Claude Opus 5.5 (`execute_opus`) → GPT-6.1 Sol
(`execute_fallback_sol61`)

Routine work is bounded and well specified: an approved plan or clear
brief, a contained blast radius, no security-sensitive, architectural,
complex-concurrency or performance-critical content. Everything else is
complex and starts on `execute_opus`. If `execute_luna` discovers the
work is not routine, it stops and names the correct route; re-dispatch
there rather than letting Luna continue. Luna never self-certifies its
own change. Purely mechanical work goes to `mechanical_haiku`
instead, with `route=deliberate-mechanical`.

Responsibilities:

-   Implement approved plans
-   Write production code
-   Implement approved designs
-   Refactor code
-   Perform migrations
-   Implement APIs
-   Implement UI
-   Implement platform-specific adapters
-   Write supporting tests

The Executor must follow the Architect's technical plan and the
Designer's approved UI specification.

If implementation reveals a material architectural flaw, escalate to
ARCHITECT rather than silently redesigning the system.

If an approved design is impractical or conflicts with platform
constraints, report the conflict to DESIGNER/ARCHITECT rather than
silently changing the design.

------------------------------------------------------------------------

### DEBUGGER

**Routine chain:** GPT-6 Luna (`debug_luna`) → Claude Opus 5.5
(`debug_fallback_opus`) → GPT-6.1 Sol (`debug_fallback_sol61`)

**Complex chain:** Claude Opus 5.5 (`debug_opus`) → GPT-6.1 Sol
(`debug_fallback_sol61`)

Routine debugging is a bounded, reproducible defect with no
security-sensitive, architectural, complex-concurrency or
performance-critical content; `debug_luna` stops and names the correct
route when that turns out to be false.

Responsibilities:

1.  Reproduce
2.  Isolate
3.  Trace
4.  Determine root cause
5.  Produce the smallest correct fix
6.  Add regression tests
7.  Verify the fix

Investigate logic, state, concurrency, lifecycle, networking,
persistence, platform-specific behavior, and integration problems.

Deliberately reroute to GPT-6.1 Sol xhigh (`debug_sol61_escalation`)
when debugging involves unusually difficult reasoning,
security-sensitive behavior, complex concurrency, or architectural
problems after simpler hypotheses are exhausted.

Do not hide symptoms or suppress errors instead of correcting root
causes.

------------------------------------------------------------------------

### TESTER

**Chain:** Claude Opus 5.5 (`test_opus`) → GPT-6.1 Sol
(`test_fallback_sol61`)

`test_sol61` is a deliberate adversarial seat (abuse cases, hostile
input, authorization boundaries, race windows, failure injection) for
security-sensitive or high-risk work not authored by the Sol family; run
it alongside `test_opus`, not instead of it. `test_haiku_support` may
generate enumerated/table-driven supporting cases that a primary tester
specified; its output is never the sole test verdict.

Responsibilities:

-   Unit tests
-   Integration tests
-   End-to-end tests
-   Regression tests
-   Edge-case discovery
-   Invalid-input testing
-   State-transition testing
-   API contract testing
-   Failure-path testing
-   Platform-specific test matrices

The Tester must actively attempt to break the implementation rather than
merely demonstrate that the happy path works.

Test applicable supported platforms:

-   Web
-   macOS
-   iOS / iPadOS
-   Android
-   Linux

Do not test Windows.

------------------------------------------------------------------------

### INTEGRATOR

**Chain:** Claude Opus 5.5 (`integrate_opus`) → GPT-6.1 Sol
(`integrate_fallback_sol61`)

Responsibilities:

-   Cross-platform consistency
-   Shared-core verification
-   Platform adapter verification
-   API compatibility
-   Feature parity
-   Build-system integration
-   Dependency compatibility
-   Lifecycle differences
-   Background execution differences
-   Storage/filesystem differences
-   Networking differences
-   Permissions
-   Packaging
-   Release integration

The Integrator must reject a feature as incomplete when it works on one
supported platform but unintentionally breaks or diverges on another.

Intentional platform differences must be documented.

------------------------------------------------------------------------

### SECURITY

**Chain:** GPT-6.1 Sol (`security_sol61`) → Claude Opus 5.5
(`security_fallback_opus`)

Responsibilities:

-   Threat modeling
-   Authentication
-   Authorization
-   Session handling
-   Cryptography usage
-   Secret handling
-   Input validation
-   API security
-   Web security
-   Mobile security
-   Desktop security
-   Local storage security
-   IPC security
-   Dependency security
-   Attack-surface analysis
-   Security-sensitive configuration

Approach the project adversarially.

Do not assume implementation choices are secure merely because they
work.

------------------------------------------------------------------------

### AUDITOR

**Chain:** Claude Opus 5.5 (`audit_opus`) → GPT-6.1 Sol
(`audit_fallback_sol61`)

Responsibilities:

-   Independent implementation audit
-   Logic errors
-   Race conditions
-   Concurrency problems
-   Resource leaks
-   Error handling
-   Unsafe assumptions
-   Architectural drift
-   Dependency risks
-   Security-sensitive mistakes
-   Performance pathologies
-   Data corruption risks
-   Missing failure handling
-   Maintainability problems

Inspect what was actually implemented rather than trusting the plan,
design, or implementation summary.

`audit_sol61_escalation` is a deliberate read-only deep investigation
when a concrete subtle correctness, concurrency, storage, security or
cross-platform question merits tracing the actual implementation. It
does not replace the routine Opus audit or edit production code.

------------------------------------------------------------------------

### REVIEWER

**Routes:** `review_sol61` for Haiku-, Luna-, Opus- or Fable-authored work
(`review_sol61_high_risk` when sensitive); `review_opus` for
Sol-authored work.

Responsibilities:

-   Final independent review
-   Compare implementation against original requirements
-   Compare implementation against architecture
-   Compare UI against approved design findings
-   Examine Tester findings
-   Examine Integrator findings
-   Examine Security findings
-   Examine Auditor findings
-   Identify unresolved problems
-   Determine whether additional work is required before completion

The Reviewer must not rubber-stamp successful builds or tests.

The REVIEWER model family must never match the family that implemented
the change, including after fallbacks. Independence is by actual model
family: Luna and Sol are distinct families even though they share the
OpenAI account.

-   Haiku, Luna, Opus or Fable implemented: `review_sol61` (or
    `review_sol61_high_risk` for sensitive work).
-   Sol implemented (including any Sol fallback seat): `review_opus`;
    never a Sol reviewer.
-   If `review_sol61` cannot run, use `review_opus` only when Opus did
    not implement the change. If no independent reviewer is available,
    report independent final review as outstanding rather than
    self-certify. Fable, Luna and the OpenRouter preset are not review
    availability fallbacks.

`review_fable_escalation` is available when a consequential issue or
conflicting specialist findings remain unresolved after the normal
independent-review route. Name that issue; this is not a general-purpose
replacement or an availability fallback. Its model must also differ
from the implementer's.

------------------------------------------------------------------------

### ADVISOR

**Passive runtime:** OpenRouter bulk preset only, no fallback (fails
closed).

**Dispatched advisory chain:** Claude Opus 5.5 (`advisor_opus`) →
GPT-6.1 Sol (`advisor_fallback_sol61`).

Fable is available only through the separately dispatched deliberate
escalations above, not the passive advisor.

------------------------------------------------------------------------

## Standard Workflow

For substantial features:

``` text
                         ARCHITECT
                             │
                             ▼
                         DESIGNER
                      Figma / Mockups
                             │
                             ▼
                        DESIGN REVIEW
                             │
                             ▼
                         EXECUTOR
                             │
          ┌──────────────────┼──────────────────┐
          ▼                  ▼                  ▼
       TESTER            INTEGRATOR          SECURITY
          │                  │                  │
          └──────────────────┼──────────────────┘
                             ▼
                           AUDITOR
                             │
                             ▼
                      DESIGNER:VERIFY
                             │
                             ▼
                         REVIEWER
                             │
                     Problems found?
                        /         \
                      YES          NO
                       │            │
                   DEBUGGER      COMPLETE
                       │
                    TESTER
                       │
             affected specialist agents
                       │
               DESIGNER:VERIFY
                 if UI affected
                       │
                   REVIEWER
```

DESIGNER may be skipped when the task has no user-facing design impact.

Do not declare substantial work complete merely because EXECUTOR
finished coding.

------------------------------------------------------------------------

## Independence Rule

Prefer model diversity.

Recommended separation:

``` text
Luna (GPT-6)     → Routine implementation and routine debugging
Haiku 5.5       → Mechanical work, read-only scouting, supporting tests;
                   opt-in bounded routine implementation/debugging trials
Opus 5.5         → Architecture, Design, complex Implementation and
                   Debugging, Testing, Integration, Audit; independent
                   review of Sol-authored work
Sol (GPT-6.1)    → Security, adversarial testing, independent final
                   review, deep investigation; last availability fallback
Fable 5.1        → Deliberate consequential architecture, product design,
                   or independent final-review escalation only
OpenRouter bulk  → Passive advisor only; never a sole verifier or final reviewer
```

The agent/model responsible for implementing a change must not be the
final reviewer; the reviewer's model family must differ from the
implementer's.

TESTER, INTEGRATOR, SECURITY, and AUDITOR should independently inspect
the implementation rather than inheriting the Executor's assumptions.

------------------------------------------------------------------------

## Parallelization

After implementation, run these independently and in parallel when OMP
supports it and there are no dependencies requiring serialization:

-   TESTER
-   INTEGRATOR
-   SECURITY
-   AUDITOR

Do not allow one agent's conclusions to bias another agent before its
independent analysis is complete.

Merge their findings afterward.

For UI work, DESIGNER:VERIFY should inspect the resulting implementation
after the relevant implementation and testing stage.

------------------------------------------------------------------------

## Task-Size Routing

### Trivial

Examples:

-   Typo
-   Formatting
-   Tiny UI adjustment that does not require redesign
-   Comment
-   Documentation correction
-   Obvious one-line fix

Use the cheapest competent model and proportionate verification
(`execute_luna`, or `mechanical_haiku` for purely mechanical
edits).

Do not invoke the entire agent pipeline.

### Medium

Default:

``` text
EXECUTOR (execute_luna if routine, else execute_opus)
→ TESTER
→ REVIEWER
```

For UI/UX work:

``` text
DESIGNER
→ EXECUTOR
→ TESTER
→ DESIGNER:VERIFY
→ REVIEWER
```

Add INTEGRATOR whenever the change can affect multiple platforms.

Add SECURITY whenever the change touches:

-   Authentication
-   Authorization
-   Networking
-   External input
-   Secrets
-   Storage
-   Cryptography
-   IPC
-   WebViews
-   URLs
-   File access
-   Permissions
-   APIs
-   User-controlled content

Work touching any of these is not routine: implement it on
`execute_opus`, not `execute_luna`.

### Substantial / High Risk

Use the full relevant pipeline:

``` text
ARCHITECT
→ DESIGNER if user-facing
→ EXECUTOR (execute_opus)
→ TESTER (+ test_sol61 when high risk) + INTEGRATOR + SECURITY + AUDITOR
→ DESIGNER:VERIFY if user-facing
→ REVIEWER
```

------------------------------------------------------------------------

## Cost-Aware Routing

Do not waste expensive model calls on mechanical work.

### Claude Haiku 5.5

After successful activation, use `mechanical_haiku`, `test_haiku_support` and
bundled `scout` / `sonic` for supporting work. Use the named executor/debugger seats
only for deliberate,
bounded routine trials; Luna remains the default. Keep primary testing,
architecture, design, integration, auditing, security and final review on their
existing Opus/Sol/Fable routes. Reasoning is enabled at high effort.

### OpenRouter bulk preset

Retained only for the passive advisor runtime; no specialist seats or fallbacks.

### GPT-6 Luna

Use for bounded routine implementation (`execute_luna`) and routine
debugging (`debug_luna`), and for bundled `task` work. Escalate
anything security-sensitive, architectural, complex-concurrency or
performance-critical to the Opus/Sol routes.

### Claude Opus 5.5

Use for:

-   Architecture
-   Figma/mockup design
-   Complex UX decisions
-   Complex implementation and refactoring
-   Complex debugging
-   Primary testing
-   Integration
-   Auditing
-   Availability fallback for Luna's routine seats and for security
-   Independent review of Sol-authored implementation
-   Advice from the separately dispatched `advisor_opus` agent

### GPT-6.1 Sol (first-party Codex only)

Use for security (`security_sol61`), adversarial testing (`test_sol61`),
final independent review (`review_sol61`), sensitive review
(`review_sol61_high_risk`), concrete deep implementation investigation
(`audit_sol61_escalation`), difficult root-cause debugging
(`debug_sol61_escalation`), and the `*_fallback_sol61` availability
seats. Never use OpenRouter or OpenCode Zen for these routes. The
reviewer must not share the implementer's model family.

------------------------------------------------------------------------

## Account Capacity (operational guidance)

These notes guide dispatch choices; OMP does not enforce them.

-   Claude Max: the x20 subscription is the main account and the x5
    subscription is a reserve. OMP routing does not select between
    Claude accounts; which one serves a request depends on the active
    credential. Preserving the reserve requires verified profile/account
    isolation. Never claim that x20/x5 selection is enforced, and never
    create profiles or switch credentials as part of routing.
-   When Claude capacity is constrained, keep routine work on Luna and reduce
    Haiku fan-out as well as Opus use: Haiku shares Anthropic capacity. Keep
    security and high-risk review on Sol.
-   When ample Claude capacity is available, Opus may be used more
    aggressively for design, complex architecture, and difficult
    debugging.
-   Luna and Sol share one OpenAI account quota; heavy Luna fan-out can
    exhaust the capacity that security and review need. Both Luna role
    bindings (`luna` and `task`) run at `:max` by the owner's choice, for
    every session on this machine, so that exhaustion risk is higher than
    at lower effort.
-   Claude capacity does not by itself trigger a Fable escalation.
    Reserve Fable for a named unresolved high-judgment decision,
    regardless of available allowance.

------------------------------------------------------------------------

## Escalation Rules

Agents should escalate based on task difficulty rather than immediately
consuming the strongest model.

Fallback (failure-driven) follows each role's chain. Escalation
(difficulty- or risk-driven) is a deliberate reroute with a
`<role>_<model>_escalation` or `<role>_<model>_high_risk` label and a
recorded reason.

A Luna routine seat that finds security-sensitive, architectural,
complex-concurrency or performance-critical work stops; re-dispatch the
work to `execute_opus` / `debug_opus`, `architect_opus` or
`security_sol61` as appropriate. This is escalation, not a fallback.

Choose Opus when escalation is primarily:

-   Architecture
-   Planning
-   Product design
-   UX
-   Implementation
-   Refactoring
-   Debugging
-   Broad reasoning

Choose GPT-6.1 Sol for security, adversarial testing, independent
detailed review, concrete deep investigation or difficult debugging
beyond the normal route; record the reason and never review
Sol-authored work with Sol.

Choose Fable deliberately when a consequential architecture or planning
decision, complex product/UX decision, or difficult independent final
review remains unresolved by the normal route. Name the issue and use
the matching `*_fable_escalation` agent. Fable is never an availability
fallback or a routine replacement for Opus.

------------------------------------------------------------------------

## Cross-Platform Rules

A cross-platform feature is not complete simply because it works on the
developer's current platform.

When applicable verify:

-   Web
-   macOS
-   iOS / iPadOS
-   Android
-   Linux

Windows is not supported.

If platform behavior intentionally differs, document why.

Prefer shared logic and clean platform abstractions over duplicated
implementations.

Avoid platform-specific forks unless required by the platform or needed
for a genuinely better native experience.

The visual identity should remain consistent across platforms without
forcing identical platform behavior.

------------------------------------------------------------------------

## Design Source of Truth

For user-facing features:

1.  DESIGNER produces the approved Figma/mockup/design specification.
2.  EXECUTOR implements it.
3.  DESIGNER:VERIFY compares implementation with the approved design.
4.  REVIEWER considers design-conformance findings before completion.

The Designer must not implement production UI.

The Executor must not silently redesign approved UI.

If implementation constraints require a design change, return the issue
to DESIGNER and, when architectural, ARCHITECT.

------------------------------------------------------------------------

## Agent Context Rules

Give sub-agents only the context necessary for their responsibility.

Always include:

-   Original requirement
-   Relevant architecture
-   Relevant design specification when applicable
-   Relevant files
-   Constraints
-   Supported platforms
-   Acceptance criteria

Do not blindly forward enormous conversation histories when a concise
task packet is sufficient.

Never remove security requirements, architectural constraints, design
requirements, acceptance criteria, or platform requirements when
compressing context.

------------------------------------------------------------------------

## Definition of Done

For applicable substantial work:

``` text
PLANNED
✓

DESIGNED
✓

IMPLEMENTED
✓

TESTED
✓

INTEGRATED
✓

SECURITY REVIEWED
✓

AUDITED
✓

DESIGN VERIFIED
✓

FINAL REVIEWED
✓
```

Skip only stages that genuinely do not apply to the task.

A successful build is not by itself DONE.

Passing tests are not by themselves DONE.

A visually correct UI is not by itself DONE.

------------------------------------------------------------------------

## Final Rule

Operate like a coordinated engineering and product team using
specialized agents, not a collection of independent coding bots.

Optimize simultaneously for:

1.  Correctness
2.  Security
3.  Product and UX quality
4.  Cross-platform consistency
5.  Maintainability
6.  Independent verification
7.  Efficient model/token usage
8.  Performance

Do not optimize token cost at the expense of correctness for high-risk
decisions.

Do not optimize implementation speed by skipping independent
verification.

Do not allow implementation convenience to silently override approved
architecture or design.

Use this routing policy as the default agent behavior for the repository
unless explicitly overridden for a specific task.
