# Recall Android TinyASR pilot

The ARM64 pilot installs alongside Recall as `com.touchmarkdes.recall.sttpilot`. Use an existing Recall test account. In **New note**, the switch selects TinyASR for that note. With the switch off, Recall uses the existing Android speech recognizer. In either mode, tapping the mic to stop opens the usual Review screen and uses the same extraction endpoint. Nothing is saved until you tap Save.

## Phone benchmark

1. Use the same Android phone, account, network, microphone position and environment for both engines. Reopen **New note** between runs. Warm up each engine with one unscored note and record cold starts separately.
2. Say each prompt below twice per engine. Alternate which engine goes first. For a release decision, use at least two speakers and a second Android phone. Add extra examples with unfamiliar names and ambiguous times.
3. Score the Review screen before making edits or saving. Compare the full person name, due date, due clock time and alert schedule independently. Score an unexpected alert or a time guessed for a date-only note as an error. Capture any empty transcript or extraction failure as a failed run.
4. Collect `adb logcat -s flutter:I` lines beginning with `RecallStt`. The logs contain engine, outcome and timing only. `speech_ms` runs from Stop to the final transcript, `extract_ms` covers the request, and `total_ms` ends at Review's first rendered frame. Report median and P95 for each engine alongside failures and per-field accuracy. The target is at least 95% of attempts below 3 seconds with no loss in name, date or reminder accuracy compared with Android speech.

Use cases comparable to the local smoke test, adjusting past times and expected dates to the time of recording.

| Say | Check in Review |
| --- | --- |
| Set a reminder for 5 a.m. to prepare a presentation with Arumugam. | Arumugam and the next 5 a.m. |
| Meet Karthikeyan tomorrow at 2 p.m. | Karthikeyan, tomorrow, 2 p.m. |
| Call Priya on the twentieth. | Priya, the intended twentieth, no clock time |
| Meet Arjun tomorrow at 3 p.m. Remind me tonight at 6 p.m. | Arjun, meeting tomorrow at 3 p.m., separate 6 p.m. reminder. Run before 6 p.m. |
| Follow up with Anand today. | Anand, Today · Any time, no individual alert |
| Call Arvind tomorrow at 11:30 a.m. | Arvind, tomorrow, 11:30 a.m. |
| Meet Mohan on December tenth at 3 p.m. | Mohan, December 10, 3 p.m. Adjust the month if it has passed. |
| Remind me to call Sujay in fifteen minutes. | Sujay and a reminder 15 minutes from now |

## Local check

The pinned TinyASR English model processed eight clips from one synthetic macOS Indian English voice. Recognition was streamed in 100 ms PCM chunks as in the Android bridge. Final decoding took 86–166 ms after the last chunk. The transcript preserved all eight date/time expressions and spelled 1 of 8 names exactly. An exploratory native run with a supplied contact shortlist produced 5 of 8 exact names at bias strength 3, including Arjun and Karthikeyan. Arumugam, Arvind, and Sujay still differed. The APK uses the unbiased model for the initial comparison.

These measurements exclude Android audio capture, device CPU differences, the extraction request, contact resolution, and the Review UI. They provide neither a stock-Android baseline nor evidence that Stop to Review is below 3 seconds on a phone. Flutter regression tests exercise the existing review and reminder flows separately.

## Build

Install a current stable Rust toolchain with the `aarch64-linux-android` Rust target, set `ANDROID_NDK_HOME`, and run `bash mobile/tool/build_tinyasr_pilot.sh` from the repo root. It fetches the pinned engine source and checksum-verified English and VAD models, then packages a debug APK. Release builds reject the pilot asset directory. The APK retains the upstream TinyASR license.

## Android emulator check

The API 36 ARM64 emulator ran the same eight speech clips through the native TinyASR decoder. Median finalization after the last audio chunk was **534 ms**, with a **446–830 ms** range. Median total decoder work was **2.02 seconds** when the clips were fed as fast as the decoder could process them. Streaming performs that work while the user is speaking. All eight clips retained their spoken date and time expressions. One of eight names matched exactly.

The host emulator process crashed during virtual microphone replay. A retry with host audio disabled returned no usable transcript in Recall, and the stock Android replay crashed the emulator again. No run reached Review, so the test yielded no paired Stop-to-Review or production latency result.

## OnePlus 11R pilot

Six matched prompts were replayed through Mac speakers into the same physical phone, alternating engine order and using Recall’s production extraction endpoint. Each prompt was measured once per engine. No test notes were saved.

| Measure | Android speech | TinyASR |
| --- | ---: | ---: |
| Median speech finalization | 2.81 s | 0.42 s |
| Median extraction request | 2.95 s | 2.74 s |
| Median Stop to Review | 5.85 s | 3.24 s |
| Stop to Review range | 4.92–6.13 s | 3.16–3.51 s |
| Review displayed in under 3 s | 0/6 | 0/6 |
| Exact person in Review | 1/6 | 2/6 |

Both engines transcribed Anand correctly, but Review displayed a different person. Running the same transcript through the local extractor returned Anand. Keep this mismatch separate from speech recognition errors. The sample uses one device and a synthetic speaker and is too small to qualify the pilot for release.

### Fast Review retest on OnePlus 11R

Pilot 1.0.12 (26) processes supported English notes locally and sends other notes through the existing production extraction endpoint. The same six synthetic prompts were replayed once per engine, with engine order reversed from the first pass.

| Measure | Android speech | TinyASR |
| --- | ---: | ---: |
| Median Stop to Review, completed runs | 2.93 s | 0.47 s |
| Under 3 s, all attempts | 3/6 | 5/6 |
| Exact person in Review | 2/6 | 1/6 |
| Local Review attempts | 3/6 | 4/6 |

One stock Android attempt returned no transcript. TinyASR's local drafts took 0.33–0.59 seconds. Its 3.53-second run used the server after it transcribed “Meet Arjun” as “Meep Arjun.” Review showed both requested times but classified the meeting as a follow-up. On the TinyASR Anand replay, Review showed Anand and Today · Any time with no alert. The sample does not demonstrate the 95% latency target or stable name accuracy across speakers. No notes were saved.

### Production extraction retest after PR #26

On the OnePlus 11R, six TinyASR replays yielded five server fallbacks and one local draft. The server fallbacks had a 3.47 s median Stop-to-Review time (2.92–4.18 s); 2 of 5 finished below 3 s. The median extraction request was 3.02 s. The local draft took 0.42 s and is excluded from the server results. Both Anand fallback attempts displayed Anand and Today · Any time with no alert. The Arjun attempts retained the separate 6 p.m. reminder but classified the meeting as a follow-up after the transcript rendered “Meet” as “Meep.” No notes were saved.

### Mumbai extraction retest after PR #27

The production `/api/extract` response and the OnePlus timing pilot confirmed execution in Mumbai (`bom1`). Six replays of the Anand, Arjun and Priya prompts yielded four server fallbacks and two local drafts. All four server fallbacks finished below 3 seconds, with a median of 1.52 s and a range of 1.48–1.78 s. Both Anand drafts showed Anand and Today · Any time with no alert. Their Stop-to-Review times were 1.49 and 1.78 s, compared with 3.89 and 4.23 s on the same phone and build before the move. No notes were saved.

The paired Anand requests spent 1.21–1.29 s in extraction as measured by the app. Server timing reported 769–831 ms inside the handler, including 556–575 ms in request preparation and checks, and no AI provider time. The Arjun fallback again kept the 6 p.m. reminder while classifying “Meep Arjun” as a follow-up. The Priya replays misheard the name but kept the intended calendar date. This is a small single-device sample.

### Indian name hints on OnePlus 11R

The opt-in pilot passes a small set of name hints to the native decoder at recording start. It includes the three pilot names and a bounded list from the signed-in account's existing Recall contacts. These hints run on the phone and do not replace transcript words or trigger contact linking.

| Same six named replays | Without hints | With selected hints |
| --- | ---: | ---: |
| Arumugam exact in Review | 0/2 | 0/2 |
| Arjun exact in Review | 0/2 | 1/2 |
| Priya exact in Review | 1/2 | 2/2 |
| Median Stop to Review | 0.78 s | 0.55 s |
| Stop to Review at or below 1.5 s | 5/6 | 6/6 |

The selected configuration took 0.42–1.41 s for the six replays. The unnamed control stayed Guest, and the unfamiliar Ananya control was transcribed as Anania. A wider final beam displayed Arjun on both runs but inserted repeated words in one transcript and took 2.39 s on that attempt. Build 30 retains the selected decoder settings and adds a separate Save-to-confirmation timer. These results use one handset and synthetic speech played through the Mac speakers.

### Save confirmation on OnePlus 11R

Build 31 reuses its connection and applies the committed Save response to the dashboard without blocking on a dashboard reload. PR #28 moved the Save handler to Mumbai. One untimed follow-up took **1.65 s** from Save to confirmation, down from **5.76 s** in build 30. The Save request and client response handling took 1.45 s; dashboard update and confirmation took 0.20 s. The Mumbai handler reported 707 ms, including 567 ms through request checks and authorization, 139 ms for the write, and 1 ms after the write. These are single-run observations. The 1.5-second ceiling was missed.

### Save and Settings verification in build 33

The OnePlus confirmed a timed test Save in 458 ms. The committed write response took 283 ms including client handling, then the dashboard and confirmation took 175 ms. Server timing reported the active combined request quota and live-session guard at 66 ms and the write at 112 ms. This is one timed-reminder test on the production Mumbai Save endpoint.

Settings now shows the installed version and build, verified as Version 1.0.12 (33), and an account-specific TinyASR switch that defaults off. The speaking screen uses the stored choice. Native HTTP connections use standard certificate verification and a one-minute idle connection lifetime. The combined Save guard checks the existing quota before a fresh session lookup and is callable only by the server role.

Android posted the synthetic timed-reminder notification while Recall was in the background. Notifications were enabled. The device used an inexact alarm window, so the delivery check confirms arrival but does not establish exact-to-the-second timing. Build 33 passed 101 Flutter tests and analyzer checks. The server gate passed the security suite and PostgreSQL tests for quota exhaustion, expired/revoked sessions, and role restrictions.
