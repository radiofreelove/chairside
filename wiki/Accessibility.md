# Accessibility

Treatment can take away focus, steady hands, and a clear view. Chairside is built for those days.

## What you can expect

| If | then |
| --- | --- |
| Small text is hard to read | Text grows up to 3.1 times, and nothing is cut off |
| Bright screens hurt | There is no pure white, no glaring blue, and nothing that flashes. The evening look is soft and dark. |
| You need more contrast | The high contrast looks follow the setting **Increase Contrast** on your device, and the website follows forced colors on Windows |
| Only one hand is free, or your hands shake | You never have to swipe. Buttons are large and stand apart, and the main one can sit under either thumb. |
| You are too tired to concentrate | One story on a page, short sentences, and an end |
| You use VoiceOver | Every button has a name, and pages are read in the order you see them |
| You would rather listen | A voice on your device reads a story aloud |
| Motion makes you sick | With **Reduce Motion**, nothing moves |
| Layers are confusing | With **Reduce Transparency**, the bar at the bottom is solid |

## The bar at the bottom

It holds six buttons with words: Filter, Comfort, Visit prep, About, Previous, and Next story. On phones it has two rows, because six buttons that are large enough for a shaking hand do not fit into one. On an iPad it has one. With very large text the buttons stand one below the other.

## How it is tested

Programs measure contrast, size, and spacing of every screen, at seven text sizes and on seven screen sizes. Apple's own accessibility audit, `performAccessibilityAudit()`, runs on a simulated iPhone and iPad.

**A program finds only some barriers.** Nobody who depends on these tools has tested the app yet, and a walk through it with VoiceOver on a real iPhone is still open. [Accessibility](../docs/accessibility.md) keeps the list.

## Tell us

If something is in your way, use [this form](https://github.com/radiofreelove/chairside/issues/new?template=accessibility_barrier.yml) or write to `editorial@readchairside.com`. A barrier that we can confirm stops the next release until it is gone.
