# Sanjaal design direction: Liquid Glass pass

Design direction and renders only. No app code changed, no dependencies added, nothing merged, nothing released.
Branch: `design-pass-liquid-glass`, cut from `polish-android-1` (`df1fbc6`). iOS untouched (paused), Wallet stays on hold,
0.5.19 stays internal-only.

Renders: `docs/design/liquid-glass/renders/`, 103 files at 2x (786 x 1704 px for a 393 x 852 screen), plus the 320 x 844 at 1.8x set and the proof set.


## 0. Implemented on this branch

The shell work is in the app now, on `design-pass-liquid-glass`, unmerged and unreleased:

| File | Change |
|---|---|
| `app/lib/glass/glass_app_bar.dart` | `ReviewedAppBar` is transparent and draws one floating capsule (`GlassHeaderShell`, radius 24, inset 8) inside the app bar band. No screen call site changed. |
| `app/lib/glass/glass_surface.dart` | New `singleRim` (one hairline plus one catch light instead of outline + inner rim + highlight) and `atmosphere` (restrained accent radial painted inside the surface, never on content). Four-state fallback: solid `#0A0A0B` / `#FFFFFF`, `0.5pt` hairline at `.12`, or `.30` when contrast is raised. |
| `app/lib/glass/glass_segment_bar.dart` | New segmented control for the Home sub-tabs: track 10, thumb 8, 13px labels, button role and selected state per option. |
| `app/lib/feed_page.dart` | Home header is the wordmark row plus that segmented control, both inside the capsule, driven by the same `DefaultTabController`. The underlined `TabBar` is gone from Home only. |
| `app/lib/glass/motion.dart` | New: the motion token table above, plus the reduce-motion helpers. |
| `app/lib/glass_nav.dart` | Five icons, label only on the selected tab at 12px (no 10px labels anywhere). Capsule radius 32 → 26, blur 22 → 30, single rim, in-shell atmosphere. `contentInset` now derives from the real bar height (58 normal, 74 large text plus a 30 dp badge band at large text only) plus its lift and gap, which is the large-text clipping fix. Every tab keeps its `Semantics` label, button role and selected state. |

Honest caveats on the implementation:

- **Not compiled or run.** There is no Flutter or Dart toolchain in this environment, so nothing here has been built, analysed or tested. It needs a build and a device pass before it goes near main.
- **The capsule sits in the app bar band.** Content does not scroll under the glass yet; making that true needs `extendBodyBehindAppBar` plus matching top insets in every list, which is a layout change I would not make untested.
- **Reels, feed cards, bubbles and every flow are untouched.** The action rail keeps its items, order and touch targets.
- The contrast fallback follows the existing `glassSettings.reduced`, `MediaQuery.highContrastOf` and `disableAnimations` switches rather than adding a new preference.


## 0b. Motion tokens

One table, `app/lib/glass/motion.dart`. Values come from the Liquid Glass specification's motion
tokens, mapped onto Sanjaal's existing 150 ms / 250 ms rhythm rather than invented per screen.

| Token | Value | Where it is used | Why this value |
|---|---|---|---|
| `micro` | 150 ms, `easeOut` | colour, opacity and label fades; nav height and label swap | the app's existing micro-transition; below ~120 ms a fade reads as a jump, above ~200 ms a tab switch feels laggy |
| `press` | 90 ms, scale `0.985` | glass buttons and tabs | spec press token; a 1.5% scale is felt as contact, not as movement, so it does not fight the scroll |
| `iconPress` | 80 ms, scale `0.96` | icon-only controls | same rule as `press`, scaled up because an icon has less mass to read |
| `disclosure` | 240 ms, `cubic-bezier(.22, 1, .36, 1)` | segment thumb, anything that reveals content | spec disclosure token; the decelerating curve makes the thumb arrive rather than stop |
| `sheet` | 250 ms, `emphasized` | nav morph, bottom sheets | already the app's sheet duration; the emphasized curve matches the segment so the two read as one system |
| `stage` | 380 ms, `emphasized` | whole-surface changes, route transitions | spec stage token; long enough to cover a full-screen change without feeling slow |
| `numericResponse` / `numericDampingFraction` | 0.28 s / 0.84 | the wallet balance and counters | spec numeric spring; under-damped enough to feel alive, damped enough that money does not wobble |
| reduce motion | every duration collapses to zero, every scale to 1 | `SanjaalMotion.of` / `SanjaalMotion.scaleOf` | one switch, no separate animation set to maintain |

Applied on this branch: the nav capsule's height and label swap, the nav item's selected state, and the
segment thumb. Press scales are defined but not yet wired, because the buttons they belong to are the
next pass; nothing here changes a gesture or a transition that did not already exist.

## 0c. The floating bar over scrolling content

- The bar keeps `extendBody: true`, so content scrolls under it and the blur samples that content. The
  proof renders show rows passing behind the capsule in normal, large-text, reduced-transparency and
  increased-contrast states.
- Badge room is reserved unconditionally, so the bar has one height per text scale whether or not a count
  exists. At normal text the capsule carries 16 dp of headroom (`_badgeHeadroom`) and the badge keeps its
  seat on the icon's top-right corner, which puts its top edge 9.4 dp below the capsule rim at 393 normal
  (14.6 at 1.8x) instead of across it. At large text the badge gets its own 34 dp band above the icon
  (`_badgeBand`) and is centred in it, so it has margin above and below at any scale. The count itself
  stops scaling at 1.3x (`_badgeScaleCap`): letting it scale to 1.8x made the pill fill the whole band,
  which is what made it read as clipped.
- **Decided 13 Dec: that room is always reserved.** It used to appear only when a count existed, so the
  bar grew 16 dp at normal text and 34 dp at 1.8x the moment a message arrived, and the list reflowed
  under it. Measured on one build: 393 normal capsule 74.0 with a count and 58.0 without, glyph tops 12.4
  against 5.5; 1.8x capsule 108.0 against 74.0, glyph tops 42.1 against 8.1. A bar that changes height when
  a message lands reads as cheap however good the material is, and a height that does not depend on state
  is the property that matters. The badge-absent rows are expected to measure 12.4 and 42.1 once this
  lands; if they do not, the reservation is wrong.
- `contentInset` is computed from `_barHeight` with badge room always included plus the bar's 8 dp lift, a
  16 dp gap and the system inset, so a badge appearing while the list is scrolled cannot hide the last row
  and the list does not jump when the count changes.
- **Preview set note.** The 83 before/after preview renders under `renders/` predate this badge change and
  still show the old seat. The 14 `proof-*` renders are current. Regenerate the preview set in one pass
  before showing those to anyone.
- Fallbacks: reduced transparency and increased contrast both swap the capsule for a solid fill with a
  `1 px` stroke at `.30` alpha, no blur and no atmosphere. The renders show the bar still reads as a bar,
  the selected tab is still obvious and no label or badge is lost.

**Device check, partly run.** The nav metrics below were measured on a device harness on 13 Dec. Still
missing: blur-on versus blur-off frame stats, the count-change and reduce-transparency states, and a
high-contrast pass. There is no Flutter, Dart or Android toolchain in this environment, so nothing was
built here. The renders prove the geometry and the fallback values; they do not prove blur cost or scroll
cost.

---

## 1. What the Liquid Glass spec is, and how far it applies

`Duoasa/Liquid-Glass-Design-Spec` is an open specification "for native Liquid Glass on macOS 26+", extracted from the
production UI of QuotaView. Its implementation path is explicitly macOS native: SwiftUI `.glassEffect` plus AppKit for
transparent windows, and it says the web reference in its appendix "is for optional exploration, not an implementation
path" (`liquid-glass.md`, appendix).

So this pass takes three things from it and leaves the rest:

- the **optical rules** (layering, no glass-on-glass, what glass needs behind it, edge treatment);
- the **token values** (radii, control heights, type steps, motion curves, opacities);
- the **four-state fallback discipline** (native glass / material fallback / reduced transparency / reduced motion).

It does not port APIs. Sanjaal keeps its existing `GlassSurface` / `RefractiveGlass` widgets (`app/lib/glass/`), which
already do the Flutter-side work (backdrop blur, drawn rims, specular line). This pass changes **what they draw**, not
how they are wired. Nothing in the spec requires a Flutter package, and no package was added.

---

## 2. Reference list, verified

Every link was opened and read. Nothing in the list is a Flutter package; the React entries are reference only.

Re-checked 13 Dec 2026: all 18 returned 200 and none is archived. Star counts read off the repo pages that day: ui-ux-pro-max-skill 162.8k, awesome-design-md 139.4k, hallmark 69.6k, impeccable 125.6k. `recordmee.com` and `skill.lounchpad.com` render with JavaScript and returned only their titles, so the pricing in those two rows was not re-verified in that pass; their identity was.

| # | Link | What it actually is | For Sanjaal |
|---|---|---|---|
| 1 | github.com/nextlevelbuilder/ui-ux-pro-max-skill | Agent skill ("UI UX Pro Max", ~162k stars): design-system generator that proposes patterns, style, palette, type, effects, anti-patterns and a pre-delivery checklist | **Design guidance** (rules, not code) |
| 2 | github.com/VoltAgent/awesome-design-md | Curated corpus of `DESIGN.md` files reverse-engineered from brand design systems; drop one in a project to steer an agent | **Design guidance** (reference corpus) |
| 3 | github.com/Nutlope/hallmark | "Anti-AI-slop design skill" by Together AI (~69k stars). Lint gates in three tiers (Floor / Reflex / Finish) that flag eyebrow-above-heading, tracked caps, one coloured word in a headline, empty frames, an email sign-up on every page. MIT | **Design guidance** (directly useful: it names the tells Bidur keeps rejecting) |
| 4 | github.com/pbakaus/impeccable | "The design vocabulary for your coding agent" (~124k stars). Commands: polish, bolder, critique, audit, init. Installs skills into the agent; languages include Dart; topics include anti-slop | **Design guidance** (review vocabulary; Dart listed, no Flutter code shipped) |
| 5 | github.com/nexu-io/open-design | OpenDesign: local-first "collaborative AI design agent workspace" desktop app (~111k stars) | Reference only (a tool, not a design source) |
| 6 | github.com/DavidHDev/react-bits | React/Next component library of animated components (~same project as #14) | Reference only (React) |
| 7 | github.com/motiondivision/motion | Motion (the animation library formerly Framer Motion), React/JS | Reference only (React) |
| 8 | recordmee.com | Recordmee: paid gallery of creator-made design videos with AI prompts/skills to recreate them; categories 3D, Agency, AI Product, Finance, Food, Health, Hotel & Travel, Industry, Portfolio, Product, Real Estate, SaaS. Pricing shown as $90 → $20, 2-day promo | Reference only (paid inspiration feed) |
| 9 | www.affectui.com | affectUI: "Agent-ready React UI for AI products" (agent runs, tool calls, approvals) | Reference only, and off-topic for a social app |
| 10 | libraries.dev | Catalogue of "libraries and models for next-gen UI" (border beam, thinking orbs, liquid metal, gooey, voice ring, magnetic UI, mood recognition) | Reference only (effect ideas) |
| 11 | motion-primitives.com | Motion-Primitives: copy-paste animated UI kit for React (Motion) | Reference only (React) |
| 12 | ui.shadcn.com | shadcn/ui: composable React + Tailwind component collection | Reference only (React) |
| 13 | cult-ui.com | Cult UI: "shadcn, expanded", ~154 animated React components | Reference only (React) |
| 14 | reactbits.dev | React Bits: 221 animated React components and backgrounds (the site for #6) | Reference only (React) |
| 15 | animate-ui.com | Animate UI: animated React primitives installed by CLI | Reference only (React) |
| 16 | 21st.dev | 21st: marketplace of 12,000+ React/Tailwind components, templates, themes | Reference only (React) |
| 17 | skill.lounchpad.com | Real site, not a typo: Lounchpad Inc's "Skill Engineer". 300+ design systems, 1,200+ prompts, 120+ Claude skills; pick a design, get the matching prompt or `DESIGN.md` | Reference only (paid prompt shop; the free part duplicates #2) |
| 18 | github.com/Duoasa/Liquid-Glass-Design-Spec | Open spec for native Liquid Glass on macOS 26+, from QuotaView's production UI. `tokens.json` is the numeric source of truth; `liquid-glass.md`, `components.md`, `surfaces.md` the rules. MIT | **Design guidance** (the only source with hard numbers this pass uses) |

Dead, misnamed or unrelated: none dead. `skill.lounchpad.com` reads like a misspelling of "launchpad" but is the vendor's
own name. `affectui.com` is unrelated to a consumer social app. `recordmee.com` and `skill.lounchpad.com` are paid
products; nothing was bought.

---

## 3. Design direction

### 3.1 Principles

1. **Glass is the shell, not the content.** Glass on navigation capsules, the app shell, primary and secondary buttons and
   small badges. Reading areas (bubbles, cards, lists, captions) sit on matte surfaces. This is the spec's
   "restrained glass" and "no glass-on-glass" rules, and it is also what keeps text legible over photos.
2. **One rim, not three.** Today `GlassSurface` draws an outline, an inner rim *and* a top highlight, which reads as a
   bordered box. The spec asks for one `0.5pt` hairline plus a single catch light on the top edge.
3. **Glass needs something behind it.** On true black, blur has nothing to sample and the capsule turns into a grey slab
   (visible in the first render pass). Fix: a low-saturation micro-aurora behind the shells on screens with no media, and
   never a black scrim over media that the glass is meant to refract.
4. **One accent.** Crimson only, as in v4. Status colours come from the existing scheme; no new hues.
5. **The fallback is a design, not a degradation.** Reduced transparency, reduced motion and high contrast each get a
   deliberate state that still reads as Sanjaal.

### 3.2 Materials and depth

| Layer | Spec | Sanjaal today | In this direction |
|---|---|---|---|
| 4 Interaction glass | buttons, capsules, badges, nav | nav capsule, headers, `GlassAction` | floating header capsule, nav capsule, composer capsule, primary/secondary buttons, badges |
| 3 Reading surface | single-layer dark inset card, `0.5pt` hairline | `#1C1C1E` / `#2C2C30` fills, full-width dividers | inset cards at `rgba(255,255,255,.055)` + `0.5pt` hairline; dividers inset 10–16px |
| 2 Atmosphere | dark micro-aurora so glass has colour to bend | none (true black) | crimson/indigo micro-aurora, 8–34% at the shell edges only |
| 1 Base | window scrim behind content | `#000` | unchanged: true black stays |

### 3.3 Blur, tint, legibility

| Token | Spec value | Sanjaal value in this direction | Why |
|---|---|---|---|
| Blur radius | not tokenised; shell-grade | `22 → 30` (`sigma`) for shells, `20` stays for full-bleed | more blur, less visible smear of the photo behind |
| Dark tint | `darkSurface.scrimTop` = white 6.2% @ 84% alpha | `rgba(10,10,12,.34)` over media, `+ .06` over aurora | current `.38 + .26 × transparency` (up to .64) goes nearly opaque and kills the refraction |
| Light tint | — | `rgba(255,255,255,.52)` | light mode needs less tint to stay legible over photos |
| Hairline | `0.5pt`, `white .07` (cards) / `.14` (shells) | shells `.5px white .14`, cards `.5px white .075` | one rim; the extra inner rim and 1px highlight are removed |
| Text on glass | black 32% shadow, radius 2, y 0.5 (dark); white 45% (light) | none | added to every label sitting on a shell |
| Reduced transparency | solid fill, `0.98` scrim, `0.5pt white .12` (`.30` when contrast is raised) | `glassSettings.reduced` → solid `#0A0A0B` + `.5px` `white .30` | existing switch, new values |
| Tint floor over photos | — | blur ≥ 20 and tint ≥ .34 dark / ≥ .52 light | keeps a 4.5:1 floor for 10–11px labels over any photo |

### 3.4 Radii and concentricity

Spec rule: `R_inner = max(0, R_outer − inset)`, continuous corners.

| Element | Today | This direction |
|---|---|---|
| Floating header capsule | — (full-bleed, radius 0) | `26` |
| Nav capsule | `32` | `26` (outer), item hit area `27` → concentric |
| Segmented control track / thumb | — | `10` / `8` (= 10 − 2 padding) |
| Sheet | `28` | `28` (unchanged, already in range) |
| Card / inset card | `12` | `14`; inner media `10` (= 14 − 4) |
| Buttons | `14` | `14` (unchanged) |
| Input / composer field | `24` inside a `24` bar | field `14` inside capsule `26` (= 26 − 12 padding) |
| Grid tile (Me) | `0` | `8` with 3px gutters |
| Bubbles | `20` with `5` on the tail | `20` with `6` (concentric-ish, less pinch) |

### 3.5 Typography

The spec's 8-step scale (10/11/12/13/14/20/24/52) maps onto Sanjaal's existing steps with no new sizes:

| Role | Spec | Sanjaal |
|---|---|---|
| micro badge | 10 semibold | 10 (nav labels, badges) |
| caption | 11 medium, monospaced digits | 11.5–12 (meta, timestamps) |
| bodySm | 12 regular | 12.5 (secondary rows) |
| body | 13 medium/semibold | 13–14 (rows, card titles) |
| cta | 14 semibold, tracking −0.2 | 14 semibold, tracking −0.15 (buttons) |
| titleSm | 20 semibold | 19–20 (app bar titles) |
| titleHero | 24 semibold, tracking −0.35 | 24 (onboarding headline) |
| priceHero | 52, tracking −1.2 | 56 w800, tracking −2.4 (wallet balance) |

Kept from the current build: tabular figures on every number (already global), tightened tracking on body text, and
`NotoDev` fallback for Devanagari. Added: the spec's monospaced-digit rule is now explicit for balances, counts and
timestamps, and text shadows on shell labels.

### 3.6 Motion

| Token | Spec | Sanjaal now | This direction |
|---|---|---|---|
| press | `easeOut 0.09s`, scale `0.985` | `150ms easeOut` (kMotionMicro) | keep `150ms` for colour/opacity, add `90ms / 0.985` scale for glass buttons |
| icon press | `easeOut 0.08s`, `0.96` | none | add |
| disclosure | `cubic-bezier(.22,1,.36,1) 0.24s` | `250ms` (kMotionSheet) | adopt the curve; keep 250ms for sheets |
| stage transition | `cubic-bezier(.22,1,.36,1) 0.38s` | Cupertino page transition | route transitions unchanged this pass |
| numeric | spring `response .28`, `dampingFraction .84` | none | add for wallet balance and counters |
| reduce motion | lock scale to 1.0, transitions `nil` | `MediaQuery.disableAnimations` honoured | extend the same switch to the new scale effects |

### 3.7 Colour

Unchanged palette. `#B3122B` light / `#FF5468` dark accent, true-black dark surfaces, white light surfaces. The only new
colour is the micro-aurora, built from the accent plus one indigo, both under 35% and only at the shell edges.

### 3.8 Fallback matrix

| State | Behaviour |
|---|---|
| Normal | glass shells with blur 30, tint per theme, one hairline, one catch light |
| Reduce transparency (`glassSettings.reduced`, system setting) | solid `#0A0A0B` (dark) / `#FFFFFF` (light), `0.5px white .12` hairline, no blur, no specular |
| Increased contrast | solid fallback + `1px` `white .30` stroke, no aurora |
| Reduce motion | identical materials, scale effects pinned to 1.0, transitions zero-length |
| Android without backdrop blur support | plain tint at the reduced-transparency values; never a half-blurred surface |

### 3.9 What changes per screen, and what does not

- **Home**: full-bleed blurred header becomes a floating glass capsule; `For you / Following` becomes a segmented control
  inside that capsule (the underline indicator goes away); nav gets one rim and radius 26. Feed cards, media, action row
  and captions are unchanged.
- **Chats**: same shell change; rows keep their geometry, dividers inset.
- **Chat thread**: header capsule; composer becomes a glass capsule with a matte field (`14`) inside; bubbles get
  concentric tails and a matte inset fill for incoming.
- **Reels**: capsule header over the video; **the action rail keeps every item and its order (like, comment, share, save,
  gift, sound) and its touch targets**. Only its label shadows and spacing are tightened, and it moves above the nav so
  nothing sits behind it.
- **Me**: capsule header, glass secondary button, segmented Posts/Saved, grid tiles get 8px radius and 3px gutters.
- **Group info / Calls / Gifts / Wallet / Onboarding**: shell and card treatment only. Copy is unchanged. Wallet is
  rendered as a visual shell with its existing locked states; no money behaviour is touched.
- **Unchanged everywhere**: every flow, every label, every empty/error string, the five-tab structure, and the rule that
  Search lives in the Home header, never in the bar.

---

## 4. Render set and coverage

103 renders in `renders/`, every one at 2x: 786 x 1704 px for a 393 x 852 screen, 640 x 1688 for the 320 x 844 at 1.8x set, plus the proof set that puts the bar over scrolling content. Copy, names and photos come from the repo's own test fixtures.

| Group | Files |
|---|---|
| Before, dark (the build before this pass) | 10: home, reels, chats, chat, wallet, me, group info, calls, gifts, Nepali onboarding |
| After, dark, new shells | the same 10 |
| After, light, new shells | the same 10 |
| After, large text (1.3x and 1.8x) | dark: home, chat, me, onboarding; light: home, onboarding; plus every screen at 320 x 844 with 1.8x type |
| Proof set | the bar over scrolling rows, badge at 1.8x, reduced-transparency and increased-contrast fallbacks |
| States, each in three modes (normal, large text, contrast fallback) | home loading / empty / error / success, calls empty / error / success, gifts loading / error, wallet error |

Success is rendered the way the app actually confirms: a floating snackbar over the screen (`Post published`, `Call connected`). Gifts and wallet have no success screen of their own, so their success state is the loaded screen and nothing was invented for them.

**Covered**: all five tabs, group info, calls, gifts, Nepali onboarding; dark and light; normal and 1.3x text; loading, empty, error and success where the screen has them; each of those states also in large text and in the contrast / reduced-transparency fallback.

**Not covered, plainly**: nothing has been built or run on a device, so these are design renders, not screenshots of the build; no iOS (paused); no tablet, foldable, RTL or 2x text; no Reels playback or motion; Nepali only on onboarding; no accessibility-tree or measured contrast audit (the fallback values are designed, not measured); the fallback set is dark only.

## 5. What to implement first (status)

Ordered by visible gain per unit of risk, all inside the existing glass widgets:

1. **Nav capsule: one rim instead of three, radius 32 → 26, label shadow.** `glass_nav.dart` + `glass_surface.dart`.
   Touches every screen, no layout change.
2. **Floating header capsule** (`ReviewedAppBar` + the four screens that use it). Biggest visible change; the segmented
   control replaces the tab underline on Home only.
3. **Fallback states** wired to the existing `glassSettings` + `MediaQuery` switches, with the values in 3.8. This is the
   part that must not regress, so it lands with #1.
4. **Micro-aurora** behind the shells on screens with no media (chats, calls, wallet, me). Without it the glass reads as a
   grey slab.
5. **Chat composer + input radii** (field 14 inside capsule 26), then button heights to 44.
6. **Motion tokens**: press 90ms/0.985, numeric spring for the wallet balance, reduced-motion guard.

Items 1 to 5 are written on this branch. Item 6 (motion tokens) and the remaining polish are not done. Reels rail, feed cards, bubble geometry and every flow stay as they are; that is the whole point of a visual pass.

---

## 6. What Bidur decided on 12 Dec, 1:37 AM

Segmented control inside the capsule. Aurora restrained and behind the shell only, not a glow on content. Five tabs as icons with the selected label only, an accessible name on every tab, no 10px labels. Large-text and contrast fallbacks carried through the state previews. Large-text nav inset fixed. All of it is done on this branch.

## 7. Nav fixes added 13 Dec, and the measured numbers

Three commits on top of `16c9e75`, as they stand on origin (the local rebuild produced different SHAs;
the trees are byte-identical):

- `a31d30d` (`0a64aa4` on the build agent's `ci/design-baseline-fix`), cherry-picked: each item column is
  laid out at the item's own width and the label scales inside its reserved slot. At 1.8x the selected
  tab's wide label used to widen the column, and the outer FittedBox then shrank the whole column, icon
  included, so the selected glyph rendered 20.9 instead of 26 and sat 2.5 dp lower. Before the gap change
  their harness measured all five at 41.1 with 12 unread and the badge top at 13.6. Their harness commits
  were not taken.
- `85df3fb`, the two 3 dp gaps in the item column become 2 dp. The column was 49.2 dp (26 icon + 3 + 4 dot
  + 3 + 13.2 label slot) inside a 48 dp box, so the FittedBox still trimmed the row at 393 normal text with
  no unread and the glyphs measured 24.8 instead of 26.0. The column is now 47.2 dp and fits with 0.8 dp to
  spare.
- `6d5731e`, this document.

Measured on device after both fixes:

| Case | Before | After |
|---|---|---|
| 393 normal, glyph height, all five, every matrix config | 24.8 | **26.0** |
| 1.8x with 12 unread, glyph height, all five | 41.1 | **42.1** |
| 1.8x with 12 unread, badge top | 13.6 | **14.6** |

The 2 dp change was right: at 393 normal the row is no longer scaled at all, so nothing was hiding in the
widget tree and the earlier guess of about 1 dp of unaccounted content height was wrong. At 1.8x the row
still scales, but uniformly, and the higher readings are the column being 2 dp shorter.

**The compact bar, measured for the first time** (run 48993305422, 393 x 844, normal text, after a real scroll):
`barHeight` 66.0, capsule 50.0, five glyphs on one line at 5.5 in the harness's units (where a 26 dp glyph
reads 12.4), no overflow. The collapsing state is sound. It is also a normal-text state only: `largeText`
is `scale(12) > 15`, which is 21.6 at 1.8x, so the bar never collapses at large text and the compact state
is never exercised at scale.

**Decided: the badge leaves the compact fit.** At compact the badge rode the same `FittedBox` as the icon,
so the pill and the count inside it shrank together: 17.1 x 13.2, with its top edge 2.2 dp below the rim.
The cause was the fit, not the corner seat. The badge now sits outside the fit in its own layer,
`Stack(fit: StackFit.expand)` around the fitted column, the badge a `Positioned` sibling at `top: 0` and
`right: (itemWidth - 26) / 2 - 4`. The item box starts 5 dp inside the rim and the icon's top edge is that
same line, so the pill clears the rim while still overlapping the icon's top-right corner, and its right
edge stays 4 dp past the icon at any item width. The 50 dp capsule and the compaction are unchanged.

Measured on device, run 48993305422 at 758900d, one build:

| Config | Capsule | Pill | Count font | Clearance to rim |
|---|---|---|---|---|
| 393 normal, expanded | 74.0 | 20.7 x 16.0 | 11.0 | 9.4 |
| 393 normal, compact | 50.0 | 20.7 x 16.0 | 11.0 | 5.5 |
| 320 at 1.8x, expanded | 108.0 | 24.4 x 21.0 | 11.0 | 14.6 |

Before the change the compact pill was 17.1 x 13.2 with 2.2 dp of clearance, so at 393 normal the compact
pill now matches the expanded pill and the clearance went from 2.2 to 5.5. The pill is not one size: it
tracks text scale up to the 1.3 clamp, so 24.4 x 21.0 belongs to 1.8x only and 20.7 x 16.0 is the 393
normal size in both states. The count font is 11.0 everywhere.

My expectations were low and are recorded that way rather than rounded away: 5.0 dp of clearance against
5.5 measured, 8.4 against 9.4, 13.2 against 14.6, and 24.4 x 21.0 at every scale against 20.7 x 16.0 at
393 normal. The harness is the fact.

No regression: all six matrix lines are identical to run 48987845373 apart from the new reading fields.

**Blur cost is not established and is not quoted.** This run's frame figures point the other way on the
same code path, so emulator run-to-run variance exceeds the effect. No frame-time number belongs in this
document until a measurement separates the two.

## Re-running the renders

`docs/design/liquid-glass/build/` holds the generator (`main.mjs` writes the HTML, Chrome headless screenshots it).
It reads icons from `app/assets/icons`, photos from `app/test/fixtures`, and expects `Inter` (variable, latin) as
`assets/inter.woff2` plus `NotoSansDevanagari.ttf` next to the HTML. Nothing is installed into the app.
