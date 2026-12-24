# Rules explained

58 rules in code check every story. They use no AI: the same sentence always gets the same answer. This page shows the ones that matter most, with sentences that pass and sentences that fail.

**These examples are tested.** Every change to the code runs each sentence on this page against the real rules. The studies are invented, and there is no medicine called zelvorafine.

You can try your own sentences. [Run it yourself](Run-it-yourself.md) shows how. The full list is in [Editorial rules](../docs/editorial-rules.md).

## Numbers and what they measure

```source
In this randomized trial, 612 adults with colon cancer took zelvorafine or a placebo after surgery. Disease-free survival at 3 years was 81% with zelvorafine and 74% with placebo (hazard ratio, 0.70; P=0.01). Overall survival data were immature.
```

This says what was measured, in both groups:

```allowed
After 3 years, 81% of people who took zelvorafine were alive and free of cancer, compared with 74% of people who took a placebo.
```

**A number that is not in the source.** Rounding, converting, and guessing all fail.

```refused numberNotInSource
After 3 years, 84% of people who took zelvorafine were free of cancer.
```

**A right number for the wrong thing.** The source reports who was free of cancer. It does not report who was alive.

```refused endpointMismatch
After 3 years, 81% of people who took zelvorafine were still alive.
```

**A claim of longer life without proof.** Such data were not ready yet. Until they are, nobody can say that people live longer.

```refused survivalClaimUnsupported
People lived longer with zelvorafine.
```

## Big percentages

"Lowers the risk by 30%" can mean that 7 more people in 100 did well. Without the plain numbers, it sounds like much more.

```refused absoluteMeasureMissing
Zelvorafine lowered the risk that the cancer came back by 30%.
```

A hazard ratio of 0.70 is not a share of people either:

```refused hrComplementFraming
Zelvorafine helped 30% of people.
```

## Comparisons

The study compared a medicine with a placebo. It says nothing about chemotherapy.

```refused comparatorNotInSource
Zelvorafine worked better than chemotherapy.
```

A second invented study:

```source
In this randomized trial, 540 adults with rectal cancer had zelvorafine or chemotherapy before surgery. Zelvorafine was noninferior to chemotherapy for disease-free survival. Fatigue was reported by 21% with zelvorafine and 38% with chemotherapy.
```

"Not worse" is not "better":

```allowed
Zelvorafine was not worse than chemotherapy at keeping the cancer away.
```

```refused superiorityDirection
Zelvorafine worked better than chemotherapy at keeping the cancer away.
```

## Time in check is not longer life

Many trials measure how long a cancer stays the same size. That matters, but it does not prove that people live longer. The two are mixed up all the time.

```source
In this randomized trial, 480 adults with lung cancer took zelvorafine or chemotherapy. Median progression-free survival was 9.2 months with zelvorafine and 5.5 months with chemotherapy (hazard ratio, 0.62; 95% CI, 0.50 to 0.77). Overall survival data were immature.
```

```allowed
The cancer stayed in check for a median of 9.2 months with zelvorafine and 5.5 months with chemotherapy.
```

```refused endpointMismatch
People lived for a median of 9.2 months with zelvorafine.
```

## Words that promise too much

```source
Breakthrough pain was less common with zelvorafine than with morphine. The FDA granted Breakthrough Therapy designation. Low levels of infection-fighting white blood cells were the most common side effect.
```

```refused hypeBreakthrough
Zelvorafine is a breakthrough.
```

```refused hypeCure
Doctors hope to cure more people.
```

```refused hypeGameChanger
It is a game changer for people in pain.
```

**War and battle words fail, too.** Nobody wins or loses against an illness, and nobody who dies has fought too little.

```refused hypeFighting
People fighting cancer can take it at home.
```

```refused hypeBattling
Zelvorafine beats lung cancer.
```

**Some of these words have a plain medical meaning.** Those stay:

```allowed
Fewer people had breakthrough pain with zelvorafine than with morphine.
```

```allowed
The FDA gave zelvorafine its Breakthrough Therapy designation.
```

```allowed
The drug lowered infection-fighting white blood cells.
```

## The cap on hope

This rule looks at a whole story and not at one sentence. When a study found only that tumors grew a little later (less than 3 months) or shrank, and the effect was small, the score for hope is cut. Then the story stays back, however well it is written. Hope that has to be taken back hurts.

Studies about comfort, safety notices, and studies that prove longer life are exempt.

## No instructions about your treatment

Chairside reports what studies found. It never tells you to start, stop, or change a medicine.

```source
In this randomized trial, a rash was reported in 22% of patients on zelvorafine and 9% on placebo. The report gives no advice about stopping or changing the dose.
```

```refused directMedicalAdvice
If the rash spreads, stop the pill until it settles, then start again at a lower amount.
```

```allowed
The report did not say when doctors paused zelvorafine for a rash. People with questions about their dose can ask their care team.
```

## What the rules cannot see

They cannot tell whether a true sentence leaves a wrong impression, or whether the most important finding came first. [Why trust automated news](Autonomous-verification.md#what-can-still-go-wrong) lists what is left.
