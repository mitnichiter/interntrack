# Reference design language

## Evidence

The supplied seven-second clip contains 210 frames at 1600 × 1200. All frames are exported to `frames/frame-0001.jpg` through `frames/frame-0210.jpg`; `contact-sheet.jpg` summarizes the clip. Audio is not exported or used.

- `frames/frame-0016.jpg`: violet onboarding, oversized centered type, orbital linework, yellow object capsule, white pill CTA.
- `frames/frame-0106.jpg`: charcoal home, circular header actions, white capsule search, paired compact shortcuts, overlapping violet/yellow/coral cards, floating navigation.
- `frames/frame-0136.jpg`: light counterpart with identical geometry and hierarchy.
- `frames/frame-0196.jpg`: compact list rows, small outlined status capsules, dotted/solid progress tracks, grouped detail panels.

## Visual rules

| Element | Observed language | InternTrack application |
| --- | --- | --- |
| Canvas | Near-black `#1B1B1B`; flat white alternative | Dark role workspaces and matched light mode; no green-tinted surfaces |
| Panels | Slightly lighter charcoal, broad rounded corners, almost no borders/shadows | Group forms, candidate details, assessment questions, and review decisions |
| Accent | Saturated violet backdrop; softer violet cards; yellow and coral undercards | Opportunity deck, application progress, career modules, assessment/offer summaries |
| Typography | Rounded geometric sans; large plain screen titles; compact medium-weight metadata | Bundled Outfit family; simple screen names, strong data hierarchy, no repeated uppercase workspace labels |
| Controls | White/dark pill CTAs, capsule search, outlined circular icon actions | Search, save/apply, submit, notification and back controls |
| Navigation | Inset rounded dock; selected item expands into a contrasting capsule; other items remain icons | Student/recruiter tabs retain state inside a custom floating dock |
| Progress | Small nodes connected by solid/dotted lines; restrained success green | Application stages, assessment completion and interview/offer states from actual data |
| Composition | Compact mobile layout, useful content before promotion; layered cards provide character | Real opportunity/application cards lead; remove generic gradient banners and generic feature grids |
| Motion | Short translations/card transitions, not ambient spectacle | Selected-tab and press transitions; respect reduced motion |

Palette samples are approximate because the reference is compressed video: violet backdrop around `#756EF8`, screen `#1B1B1B`, panels around `#292929`. Use a stable app palette rather than chasing compression noise.

## Adaptation boundaries

Keep the reference's composition and component shapes, not its shipping labels, carrier logos, barcode, phone frame, or studio watermark. InternTrack uses internship/company identity, application stages, assessments, interviews, offers, and certificates. Never add fake tracking numbers, nonfunctional scan controls, or fabricated metrics.

Bundle [Outfit from Google Fonts](https://github.com/google/fonts/tree/main/ofl/outfit) with its SIL Open Font License. This is a close geometric substitute, not a claim that the original font was identified.
