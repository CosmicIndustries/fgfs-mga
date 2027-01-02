# Aeronautical Decision-Making (ADM) Training Module

**Status:** Proposed design specification  
**Target:** `mga-lessons` FlightGear add-on  
**Primary training aircraft:** PA-28-161 Warrior II / PA-28 Archer  
**Scope:** Scenario-based ADM instruction, risk recognition, decision rationale, and debriefing.

## 1. Purpose

Add an Aeronautical Decision-Making (ADM) training layer to the existing scored lesson system. The module should teach students to recognize changing risk, assess available options, make and communicate a defensible decision, and evaluate the result.

ADM is not a replacement for aircraft checklists, the POH/AFM, instructor direction, ATC, or approved operating procedures. The simulator must not invent aircraft-specific emergency actions. Any aircraft procedure presented in a scenario must be sourced from the applicable aircraft documentation and reviewed by a qualified instructor.

## 2. Relationship to existing lessons

Keep ADM as a separate instructional layer that can be attached to existing and future lessons:

- Existing procedural lessons continue to teach aircraft handling and defined maneuvers.
- The ADM layer introduces scenario events and changing operational context.
- The debrief links the student's decision and rationale to the recorded flight state.
- The same framework should be aircraft-agnostic; aircraft-specific data and procedures remain in their respective lesson/aircraft definitions.

Initial integration target: PA-28 Warrior pattern and cross-country lessons operating from KEZM.

## 3. Instructional frameworks

### 3.1 IM SAFE — pilot fitness

- **I** — Illness
- **M** — Medication
- **S** — Stress
- **A** — Alcohol
- **F** — Fatigue
- **E** — Emotion / Eating (teach the exact variant used by the selected FAA/instructor reference)

Use as a preflight self-assessment prompt. The module must not diagnose fitness to fly or override a student's, instructor's, or operator's no-go decision.

### 3.2 PAVE — risk identification

- **P** — Pilot
- **A** — Aircraft
- **V** — enVironment
- **E** — External pressures

Use to organize hazards and risk controls before and during a scenario.

### 3.3 DECIDE — decision process

- **D** — Detect a change
- **E** — Estimate the need to counter or react to the change
- **C** — Choose a desirable outcome
- **I** — Identify actions
- **D** — Do the necessary actions
- **E** — Evaluate the effect

Use as a reflective decision cycle, not as a rigid substitute for immediate aircraft control or a checklist.

### 3.4 Aviate, Navigate, Communicate

Teach this as a prioritization heuristic: maintain aircraft control, determine a safe flight path or destination, then communicate as workload and conditions permit. Scenarios must preserve the primacy of aircraft control and must not penalize a student for delaying nonessential communication while handling an immediate aircraft-control task.

## 4. Scenario catalogue — initial set

### ADM-001: Deteriorating weather

**Setup:** A VFR training flight departs with acceptable conditions. Forecast and observed conditions evolve so that the planned route or destination becomes progressively less suitable.

**Learning objectives:**
- Distinguish current conditions from forecast trend.
- Identify applicable personal minimums and VFR limitations.
- Reassess PAVE risks as conditions change.
- Identify suitable alternatives early and explain a diversion or no-go decision.

**Evaluation:** Timely recognition, use of available weather information, conservative option selection, and clear rationale. Do not reward pressing on to the original destination.

### ADM-002: Abnormal aircraft indication

**Setup:** A non-normal indication appears during a routine phase of flight.

**Learning objectives:**
- Maintain aircraft control and manage workload.
- Recognize and describe the indication without guessing at its cause.
- Select the applicable aircraft checklist or instructor-approved reference.
- Decide whether continuation, landing, or diversion is appropriate based on the approved procedure and scenario context.

**Safety boundary:** Do not generate generic memory-item actions or model-specific emergency steps. Present the applicable POH/AFM checklist reference for instructor validation.

### ADM-003: External pressure and ATC delay

**Setup:** Schedule pressure and an ATC delay conflict with the student's original plan.

**Learning objectives:**
- Recognize external pressure and hazardous attitudes.
- Avoid allowing schedule or destination pressure to erode personal minimums.
- Maintain aircraft control and comply with applicable ATC instructions while choosing a safe alternative.
- Communicate a changed plan when workload permits.

### ADM-004: Abnormal takeoff / departure decision

**Setup:** A takeoff scenario includes a simulated abnormal cue at a configurable point in the departure.

**Learning objectives:**
- Use a pre-departure briefing and aircraft-specific decision criteria.
- Recognize that runway remaining, aircraft state, and the approved procedure matter.
- Apply only the aircraft-specific procedure validated for the selected model and training context.
- Debrief the decision against the pre-briefed plan.

**Safety boundary:** This is an instructional scenario, not a universal rejected-takeoff or airborne-emergency procedure. Do not encode a one-size-fits-all response. Instructor approval and aircraft-specific source validation are required before implementation.

## 5. Scenario data model

Each scenario should declare:

- Stable scenario ID and revision.
- Applicable aircraft / lesson compatibility.
- Initial conditions and trigger conditions.
- Event timeline and observable cues.
- Relevant weather, airport, terrain, traffic, and aircraft-state context.
- Decision prompts and available information sources.
- Instructor-approved references, where aircraft procedures are involved.
- Expected risk-management behaviors and acceptable alternative decisions.
- Debrief rubric and evidence fields.

Keep scenario definitions declarative where practical. Do not hard-code training content into the telemetry collector.

## 6. Telemetry and debrief

Capture only data needed to support the learning objective, such as:

- Time-stamped aircraft state: position, altitude, airspeed, attitude, vertical speed, and configuration where available.
- Scenario event and cue timestamps.
- Student-selected option, decision timestamp, and optional free-text rationale.
- Relevant weather / environment state available to the simulator.
- Checklist or reference selected by the student.
- Communication events available through the simulation.

The debrief should reconstruct the decision timeline and show what information was available at each point. Clearly distinguish simulator telemetry from student-entered rationale and instructor assessment.

## 7. Evaluation rubric

Do not grade solely on reaching the planned destination or completing the lesson. Evaluate:

1. Hazard recognition — did the student notice the relevant change?
2. Risk assessment — did the student identify the affected PAVE elements?
3. Option quality — were reasonable alternatives considered?
4. Timeliness — was the decision made before options became unnecessarily constrained?
5. Prioritization — was aircraft control protected?
6. Procedure discipline — were approved references used where applicable?
7. Communication — was the changed plan communicated when workload permitted?
8. Reassessment — did the student evaluate whether the action reduced risk?

Allow more than one defensible decision where context supports it. Record the rationale and evidence; avoid false precision in numerical scores.

## 8. Implementation phases

### Phase 0 — design and validation
- Review existing `mga-lessons` event, scoring, coach, and debrief interfaces.
- Agree scenario schema and event API.
- Validate all aircraft-specific references with the applicable POH/AFM and instructor.
- Define privacy-conscious telemetry retention.

### Phase 1 — static ADM lesson
- Add a non-flight interactive lesson covering IM SAFE, PAVE, DECIDE, and Aviate–Navigate–Communicate.
- Add recall questions and short decision vignettes.
- No changes to flight dynamics or aircraft controls.

### Phase 2 — scenario event layer
- Implement ADM-001 weather trend and ADM-003 external-pressure scenarios.
- Add event timeline and decision capture.
- Integrate with existing coach and lesson debrief.

### Phase 3 — aircraft-specific abnormal scenarios
- Add ADM-002 and ADM-004 only after instructor review and source validation.
- Keep procedural references tied to the selected aircraft and configuration.

### Phase 4 — validation
- Add unit tests for scenario triggers, event ordering, scoring, and debrief serialization.
- Add deterministic scenario replay tests.
- Verify no scenario silently changes aircraft controls or bypasses existing lesson safety behavior.
- Test on the supported FlightGear version and target hardware.

## 9. Acceptance criteria

- ADM content is accessible without breaking existing lessons.
- Scenario triggers are deterministic and reproducible.
- Every decision prompt is timestamped and linked to the scenario state.
- Debriefs show evidence and explain the rubric.
- Multiple safe decisions can receive credit when justified by the scenario.
- No unvalidated aircraft-specific emergency procedure is generated.
- Existing lesson and board checks continue to pass.
- Documentation clearly states that simulator training supplements, but does not replace, instructor-led training or approved aircraft documentation.

## 10. References to validate during implementation

Use current authoritative material and record the exact edition/revision in the implementation:

- FAA *Pilot's Handbook of Aeronautical Knowledge*, aeronautical decision-making and risk management material.
- FAA *Aviation Instructor's Handbook*, risk management / ADM instructional material.
- FAA *Airplane Flying Handbook*, applicable aircraft-operation and emergency-training material.
- Applicable aircraft POH/AFM and checklist for each modeled aircraft.
- Current ACS for the certificate/rating and task being trained.

Do not treat this specification as an FAA-approved curriculum or an aircraft operating procedure.
