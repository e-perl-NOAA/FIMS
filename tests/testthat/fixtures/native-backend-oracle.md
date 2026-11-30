# Historical native comparison oracle

`native-backend-oracle.rds` contains pointer-free results freshly evaluated
with the native implementation at `1e5a64a8`, before the Julia-only cutover.
Its provenance records the R version and native DLL checksum. It does not
contain a native objective, external pointer, or native module object.

The `deterministic` cases reproduce the former live comparison fixtures:
EWAA and VonBertalanffySchnute growth, each at two initial fishing-mortality
settings (log F shifts of 0 and 0.01). Recruitment random effects are treated
as fixed parameters for joint-objective comparisons.

The `optimized` cases estimate one catchability parameter, with or without
one recruitment random effect, under each growth model. They retain the
marginal objective, joint objective, estimates and standard errors.

To regenerate, use a separate checkout of the historical revision with its
working native backend and the fixture construction from that revision's
`tests/testthat/test-julia-backend.R`. Capture each native objective and report
after evaluation, and each optimized result after checking convergence and a
positive-definite Hessian. Do not generate replacement expectations using
Julia. The parameter tibbles and input data are included in the fixture.

R-to-Julia integration regressions retain the comparison tolerances: `1e-8`
for deterministic objectives/reports, `1e-6` for optimized objectives, and
`1e-4` for optimized estimates and standard errors. These narrow cases do not
prove parity for every model, prior, or estimation configuration. The former
native comparison job remains reproducible from the historical revision.

`native-full-model-oracle.rds` captures the full 49-fixed/29-random example
fit at that same revision. Parameter estimates are taken from the native
uncertainty report at full precision rather than the rounded native JSON. The
joint objective and reports were re-evaluated in the native backend at those
exact values, treating recruitment deviations as fixed. The Julia regression
evaluates the same point; it does not establish optimized-fit or uncertainty
parity.

`native-full-uncertainty-oracle.rds` independently refits that full example
in the historical native checkout, starting from its saved optimum. It retains
full-precision fixed/random estimates, the complete 78-effect covariance
obtained from TMB's joint precision, and native derived-report standard errors.
Native parameter IDs were recovered from the original full-precision mapping;
the independently refitted values agree with that mapping within `1.4e-7`.
The fixture contains only R values, not native pointers. The bundled Julia fit
is compared with this reference at the existing `1e-6` objective and `1e-4`
optimized-estimate/uncertainty tolerances. This saved-fit gate does not replace
the fresh real-bridge integration gates or prove all supported combinations.

`native-configuration-oracle.rds` adds five-year, two-fleet configurations:
joint selectivity, catchability and recruitment estimation with six fixed and
four random effects, with and without priors; and growth-derived
VonBertalanffySchnute length compositions with nine fixed and four random
effects. Constants and starting values use the independent full native fit
where applicable. Comparisons cover two nonoptimal marginal objectives,
gradients and conditional reports, optimized joint/marginal objectives,
parameter estimates, the complete covariance and 32 derived-report SE families.

The historical high-level native initializer does not accept `priors`.
For the two prior cases, the oracle adds independent R `stats::dnorm` and
`stats::dlnorm` log densities and analytic gradients to the native marginal
objective. These priors target fixed effects only, so native conditional
random modes are unchanged. Normal and lognormal families cover identity
and exponentiated growth parameters; no change-of-variables Jacobian is
added to a prior on a documented parameter scale. Density gradients were
checked by centered finite differences at both comparison points.
`TMB::sdreport()` receives the augmented marginal Hessian via `hessian.fixed`,
including its contribution to fixed/random covariance and report SEs.
Growth parameter estimates and SEs are converted from log optimization
coordinates to their documented natural scale by the delta method; the
stored covariance remains in optimization coordinates.

To regenerate these cases, use the historical native checkout and DLL
identified in the fixture provenance, the stored per-case data, parameter
tibbles and priors, and the independent R density calculations above.
Optimize with `nlminb` (400 iterations/1,000 evaluations per attempt and up
to three restarts), requiring convergence, gradient below `1e-3` and
positive-definite uncertainty. Evaluate both stored fixed-coordinate points.
Use `optimHess` on the augmented analytic gradient with step `1e-4` before
calling `sdreport(getJointPrecision = TRUE)`. Do not use Julia to generate
or repair these expectations. Random-effect priors and every supported
configuration are not established by this fixture.

## Independent random-effect-prior reference (N1)

`native-random-prior-oracle.rds` contains a fresh native-only reference for
the five-year, two-fleet EWAA assessment, with six jointly estimated fixed
effects and four coupled recruitment deviations. It reuses the existing
configuration fixture's input, full-precision starts, six fixed-effect priors
and semantic parameter mapping, not Julia outputs. Two cases retain the same
fixed priors: `EWAA-fixed-prior-control` and `EWAA-random-priors`.
The verified generator, fixture and consistency regression are committed at
`0c6787b1`.

The augmented case adds normal priors directly on `log_devs` for recruitment
years 2 and 4, with means -0.35/0.25 and standard deviations 0.12/0.18.
These are identity-scale densities on the documented log-deviation parameter.
Existing normal and lognormal fixed-effect priors remain unchanged.

The historical FIMS initializer still does not accept priors. Instead, the
generator builds its native TMB **joint** tape with `random = NULL`, preserving
the existing recruitment-process likelihood and parameter registration.
Independent R density values, analytic scores and analytic prior curvature
augment that joint objective **before** conditional random-mode solving.
Damped Newton solves use the augmented random Hessian and require small score
residuals. Near floating-point objective resolution, a step must improve the
score residual; failures are explicit. Laplace adjustment uses the augmented
random Hessian, not the original native marginal objective plus a prior.

Marginal gradients use the joint score, implicit mode sensitivity and
five-point derivatives of native random curvature. They are independently
checked against five-point differences of the fully re-solved marginal
objective. Marginal Hessians and covariance are checked with both 0.001 and
0.0005 steps. Fixed covariance, conditional random covariance, mode
sensitivity and fixed/random cross-covariance are retained explicitly.
Native TMB AD report Jacobians propagate that augmented full covariance;
`sdreport` is not allowed to redo unaugmented random integration.

Each case stores two genuinely nonoptimal fixed-coordinate evaluations,
conditional modes/scores, joint and marginal objectives, native/prior random
curvature, prior contributions, gradients and reports. Optimized results
include complete positive-definite 10-by-10 covariance, parameter SEs and
32 common derived-report SE families (2,216 rows). The fixed-prior control
also reproduces the existing native configuration reference at its original
comparison tolerances.
As in the earlier fixed-prior fixture, report `jnll` includes priors while
the original native `nll_components` remain native-only. Independent
`prior_nll_components` are stored separately; both sums recover the joint total.

At the first stored fixed point, the added random priors shift a mode by
0.180096 and change the random Hessian. The saved post-marginalization
counterexample differs from the correct marginal objective by 4.3015342.
The optimized fixed-prior control has marginal/joint objectives
556.044078457083/549.507462313124; the random-prior case has
573.877468171400/567.062505237120. Maximum fixed gradients are below `1e-3`;
optimized random scores are below `6e-13`. Point-gradient cross-check errors
are below `9e-10`, and halving both derivative steps changes marginal Hessian
entries by less than `1.3e-8`.

### Regeneration

Run in **fresh R from the candidate repository root**, with the separate
historical native checkout/DLL already prepared. No native compilation or
Julia initialization is performed:

```powershell
$Rscript = 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe'
$NativeSource = 'C:\benchmarks\native-oracle'
$env:OPENBLAS_NUM_THREADS = '1'
& $Rscript --vanilla data-raw\generate_native_random_prior_oracle.R $NativeSource C:\benchmarks\native-random-prior-new.rds
```

The output path must be new and its parent directory must exist. The generator
verifies the loaded native DLL against the original fixture, checks baseline
native Laplace agreement, prior scores/curvature, conditional convergence,
derivative step stability, covariance validity and the post-marginalization
counterexample before saving. Its provenance records declared native revision
`1e5a64a8`, loaded DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`, native R-source
hashes, input/generator hashes, R 4.6.2, TMB 1.9.21 and optimizer controls
(400 iterations/1,000 evaluations, up to three restarts).

Two fresh runs on the preserved Windows native environment produced
byte-identical pointer-free RDS files, MD5
`d4d40b794b74d47a3eed6bfb948a8bbe`. The R-only fixture-consistency regression
checks independent prior scores, random curvature, Laplace placement and
covariance decomposition.

N1 captures independent expectations; no Julia results were used to construct
or repair this reference.

### Real-Julia comparison (N2)

For N2, the test `real Julia joint configurations retain native gradients and uncertainty`
included both cases alongside the three earlier configuration references.
Fresh real R 4.6.2/Julia 1.10.10 execution passed **419 assertions across five
optimized fits and ten nonoptimal fixed points**. No production changes,
reference regeneration or tolerance relaxations were needed; the native fixture
MD5 remains `d4d40b794b74d47a3eed6bfb948a8bbe`.

The added comparisons verify prior component indices, distributions, means,
SDs and identity scales, including the retained six fixed priors. They compare
conditional modes, per-prior contributions, joint/marginal values and scores,
joint and marginal curvature, complete covariance and all 32 common report-SE
families. At each nonoptimal point, an all-active joint evaluation checks
native scores augmented by independent analytic R prior scores. Removing only
random priors at the **same augmented mode** recovers the native random
curvature; the difference equals the independent prior Hessian. Paired cases
also compare the changed modes, random curvature and optimized covariance.

Enable `FIMS_RUN_JULIA_INTEGRATION=true` and select Julia explicitly with
`JULIA_HOME`/`JULIA_BINDIR`. The existing real-integration CI paths run this
expanded test. To run the backend regression file locally from the repository
root, with the bridge already prepared:

```powershell
$env:FIMS_RUN_JULIA_INTEGRATION = 'true'
$env:JULIA_HOME = 'C:\path\to\julia\bin'
$env:JULIA_BINDIR = $env:JULIA_HOME
$env:JULIA_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla -e 'pkgload::load_all(compile=FALSE, quiet=TRUE, helpers=FALSE); testthat::test_file("tests/testthat/test-julia-backend.R", reporter="summary", load_helpers=FALSE, stop_on_failure=TRUE)'
```

That command runs the other opt-in bridge tests too. The N2 validation selected
only the named configuration test in a fresh process; the entire R regression
file also passed separately with opt-in bridge tests disabled. Mocked checks
were not counted toward the 419 real comparisons. N2 closes this bounded gate,
not all prior families or supported model combinations.

## Independent DoubleLogistic reference (N3)

`native-double-logistic-oracle.rds` adds a five-year, 12-age, two-fleet EWAA
assessment with **all eight DoubleLogistic parameters jointly estimated**,
plus survey catchability and recruitment level, and four coupled recruitment
random effects. Unlike a nearly Logistic fit with an unidentifiable descending
limb, both inflection points lie within the modeled ages. No added priors are
needed. Other parameters retain the bounded configuration reference's constants.

The generator `data-raw/generate_native_double_logistic_oracle.R` runs only
the historical native backend. Its known generating curves differ by fleet:
ascending inflection/slope and descending inflection/slope are
`2.2/1.3/8.5/0.8` for `fleet1` and `3.1/1.1/9.7/1.2` for `survey1`.
Native expected catch and index become deterministic observations;
native age/length composition probabilities become integer samples of 200
using largest-remainder allocation. The independent starting selectivity
parameters perturb both limbs away from those generating values.

Two genuinely nonoptimal fixed points, separated by 0.01 in each coordinate,
retain conditional modes, joint scores/Hessians, marginal gradients and all
conditional reports. Fresh native `nlminb` fitting (400 iterations/1,000
evaluations per attempt, up to three restarts) gives marginal/joint objectives
`445.695208967045/439.033294374469`, convergence zero and maximum marginal
gradient `0.000175849` or less. All eight fitted selectivity parameters are
within 0.1 of their generating values and have positive SEs below 0.3.
The complete 14-by-14 covariance is positive definite; native TMB AD report
Jacobians provide 2,216 derived rows across 32 SE families. Marginal covariance
is also checked with the numerical gradient-difference step halved from
`1e-4` to `5e-5`. Off-diagonal random curvature confirms coupled effects.

Provenance retains declared native revision `1e5a64a8`, native DLL MD5
`7791104ab1295dcec1725062eb5f1f0a`, native R-source hashes, input/generator hashes,
R 4.6.2, TMB 1.9.21 and optimizer controls. Two fresh native-only processes
generated byte-identical pointer-free fixtures, MD5
`5151032bb90d6dd116bbd1d61be24f16`. No Julia results constructed or repaired
the native expectations.

Regenerate from the candidate repository root using the separately prepared
historical checkout/DLL and a **new output path**:

```powershell
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_double_logistic_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-double-logistic-new.rds
```

The generator emits an R sampling profile and progress log alongside the new
output. It verifies convergence, conditional scores, Laplace adjustment,
covariance validity/stability and selectivity identifiability before saving.
The R-only fixture regression separately checks native synthetic observation
rounding/sample sizes, identifiable estimates, curvature and Laplace placement.

For N3, the expanded real bridge test passed **534 assertions across six optimized
fits and twelve nonoptimal points** in fresh R 4.6.2/Julia 1.10.10 execution
with single-thread settings. N3 adds comparisons of both fleets' parameter
ownership, joint/marginal values and gradients, conditional modes, joint and
marginal Hessians, complete covariance, derived estimates and all 32 report-SE
families. It uses the unchanged `1e-8` deterministic objective/report/mode,
`1e-6` nonoptimal derivative and optimized-objective, and `1e-4` optimized
estimate/curvature/covariance/SE tolerances. The opt-in command above includes
this case automatically, as do the existing real-integration CI paths.
No production changes were required. This bounded case closes N3, not every
selectivity/growth/prior combination or the overall migration.

## Independent static AgeSpecific references (N4)

`native-static-selectivity-oracle.rds` covers two five-year, 12-age,
two-fleet assessments with EWAA growth and four coupled recruitment random
effects. Native-generated catch/index observations and largest-remainder
multinomial samples of 200 provide identifiable, nonuniform age patterns
that differ between fleets. Starting selectivity logits are shifted by 0.15
from their generating values. No additional priors are used.

| Case | Fleet layouts | Estimated fixed effects | Full covariance |
| --- | --- | --- | --- |
| `AgeSpecific-per-age` | 12 per-age logits in each fleet | 22 selectivity logits, survey catchability, recruitment level | 28-by-28 |
| `AgeSpecific-scalar-mixed` | One unindexed fishing logit, 12 survey logits | One scalar and 11 age logits, survey catchability, recruitment level | 18-by-18 |

Each per-age vector fixes age 6 at selectivity 0.9 to anchor its scale,
including the survey's otherwise confounded selectivity/catchability scale.
Fishing mortalities and the remaining confounded effects stay fixed in both
cases; the scalar fishing selectivity remains estimable. All estimated
selectivity logits have finite, positive SEs below 1. The native marginal/
joint objectives are `477.170685289972/470.393919467990` for per-age and
`483.256036646988/476.016117476143` for scalar/mixed. Both converge with
maximum fixed gradients below `0.000162` and positive-definite covariance.

The reproducible generator `data-raw/generate_native_static_selectivity_oracle.R`
uses the preserved native DLL and R implementation, not Julia. Two nonoptimal
points per case retain marginal gradients, conditional modes, joint scores/
Hessians and reports. Native TMB AD report Jacobians provide 2,216 derived
rows across 32 SE families. Marginal covariance is checked with gradient
differencing steps `1e-4` and `5e-5`. Native declared revision, DLL/R-source
hashes, input/generator hashes, R 4.6.2, TMB 1.9.21 and optimizer controls
(400 iterations/1,000 evaluations per attempt, up to three restarts) are saved.
Two fresh native-only processes produce byte-identical pointer-free fixtures,
MD5 `7b6ffd6fc4411e10e2ba98ebf787f7aa`.

Regenerate from the candidate root with the separately prepared historical
checkout/DLL and a **new output path**:

```powershell
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_static_selectivity_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-static-selectivity-new.rds
```

Progress logs and an R sampling profile are emitted beside the output.
The R-only consistency test verifies scalar/per-age broadcasting against
native fishing mortality, anchored logits, valid/stable covariance,
conditional scores and Laplace placement.

The real configuration test reverses AgeSpecific fleet and age input rows
before initializing Julia. It checks canonical serialization, lengths/offsets,
fixed masks, fleet/age ownership, preserved anchors, conditional modes,
joint/marginal objectives and derivatives, full covariance, derived estimates
and all 32 report-SE families. This exposed and fixed R extraction using the
input tibble's fleet order instead of the serialized data fleet order; the
numerical objective, optimizer, covariance calculations and tolerances did
not change. Constant parameter SEs remain unavailable, not fitted uncertainty.

The native scalar output labels its single vector slot with the first modeled
age, although its input is unindexed and the native kernel broadcasts it.
The fixture retains that native metadata unchanged. Only the comparison key
is normalized to the original input's unindexed `age = NA`; no numeric native
expectations are changed or regenerated to agree with Julia.

Fresh real R 4.6.2/Julia 1.10.10 execution, with explicit Julia selection and
single-thread settings, passes **778 assertions across eight optimized fits
and sixteen nonoptimal points**, without failures, errors or skips. The full
R backend regression file also passes separately with its five opt-in bridge
tests skipped; its 18 new R-only fixture checks do not count as real-Julia
evidence. The opt-in command in the N2 section and existing integration CI
paths include both cases. N4 closes static layouts only; N5 below adds
year-by-age selectivity.

## Independent year-by-age AgeSpecific reference (N5)

`native-yearly-selectivity-oracle.rds` adds a five-year, 12-age assessment
with a **60-logit year-by-age fishing vector and 12-logit static survey vector**.
Ages 2, 5 and 9 are estimated in every fishing year and in the survey; other
logits and fishing mortalities remain fixed to remove confounding. Survey
catchability and recruitment level are also estimated, giving 20 fixed and
four coupled recruitment random effects. No additional priors are used.
The year and age patterns are nonuniform and differ between fleets.

The native-only generator `data-raw/generate_native_yearly_selectivity_oracle.R`
uses the preserved historical DLL and R implementation. Observations come
from the native truth report, with largest-remainder integer multinomial
samples and likelihood sample sizes of 1,000. Estimated logits start 0.15
away from truth. The native fit converges with maximum fixed gradient
`0.000138322621382`, marginal/joint objectives
`678.360261724154/668.838910940096`, and positive-definite 24-by-24 covariance
(smallest eigenvalue `0.000218174773060`). Estimated selectivity SEs range
from `0.06551` to `0.61269`.

The historical native numerical kernel supports year-by-age selectivity,
but its JSON declares only `n_ages = 12` for the 60-element fishing vector.
The historical high-level `get_estimates()` therefore cannot reshape it.
The generator preserves the original selectivity JSON in
`native_selectivity_metadata`, changes only the fishing vector's local
dimension descriptor to `[n_years, n_ages] = [5, 12]`, then invokes the
historical reshaper. Registered vector slots are matched to original canonical
input year/age coordinates. Native JSON inputs have six-significant-digit
serialization, so their metadata validation uses `1e-5`; registered active
starts are independently checked at full precision (`1e-14`). Neither native
numeric kernels nor any comparison tolerances are changed. All objective,
gradient, Hessian, covariance and report expectations come from native TMB,
never Julia.

The fixture retains two nonoptimal points with conditional modes, joint scores/
Hessians, marginal gradients and reports; optimized joint/marginal Hessians;
and native AD uncertainty for 2,216 report rows in 32 families. Halving the
gradient-differencing step from `1e-4` to `5e-5` verifies marginal covariance
stability. Provenance includes historical revision `1e5a64a8`, native DLL MD5
`7791104ab1295dcec1725062eb5f1f0a`, R-source, generator and input hashes,
R 4.6.2, TMB 1.9.21 and optimizer controls. Two fresh native-only processes
produce byte-identical pointer-free fixtures, MD5
`1e40ac6b0ac843135356d7c81d384f57`.

Regenerate from the candidate root with the prepared historical checkout/DLL
and a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_yearly_selectivity_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-yearly-selectivity-new.rds
```

The R-only consistency test checks native fishing mortality against the
independent R calculation `plogis(year_age_logits) * exp(yearly_log_Fmort)`,
year/age slot ownership, original JSON metadata, covariance, conditional
scores and Laplace placement. Its 15 assertions are not real-bridge evidence.

The real configuration test reverses fleet, year and age input rows and checks
canonical 60/12 serialization, offsets 1/61, masks, constants, fitted parameter
ownership, conditional modes, objectives, joint/marginal derivatives and
complete covariance. Derived estimates and SEs are joined by module, fleet,
label, year, age and length, verifying all 32 families. Three deliberately
corrupted layouts (year/age transpose, swapped years, swapped fleet blocks)
must each change both joint objective and fishing mortality.

Fresh real R 4.6.2/Julia 1.10.10 execution with explicit Julia selection and
single-thread settings passes **906 assertions across nine optimized fits and
eighteen nonoptimal points**, with no failures, errors or skips. The full R
backend regression file also passes separately with its five opt-in bridge
tests skipped. Use the existing opt-in command in the N2 section; the same
integration CI paths include this new case. No production optimizer or
derivative code changed, so the existing P6 evidence is not invalidated;
this numerical gate is not a new performance measurement.

## Independent delta-method growth reference (N6)

The original `native-backend-oracle.rds` deterministic VonBertalanffySchnute
cases and `native-configuration-oracle.rds`'s
`VonBertalanffySchnute-joint-priors` case use **two-reference-age SD
interpolation**, with SD inputs 28 and 73 at ages 1 and 12. They do not
exercise the alternate six-parameter delta-method variability route.

`native-growth-delta-oracle.rds` adds that missing route using the historical
native kernel, DLL and R implementation. Its five-year, 12-age, two-fleet
assessment uses growth-derived age-to-length conversion, not a supplied
conversion matrix. Catch/index observations and integer largest-remainder
composition samples of 1,000 are generated by the native model; the
multinomial likelihood sample sizes are also 1,000. No added priors are used.

The variability inputs are three working-scale log SDs and three transformed
correlations. Generating SDs are `0.11`, `0.1` and `0.32`; correlation
coordinates are `0.3`, `-0.25` and `0.2`, transformed by
`2 * plogis(value) - 1`. The fit jointly estimates the two reference lengths,
growth coefficient and three log SDs, survey catchability and recruitment
level, with four coupled recruitment random effects: **eight fixed and four
random effects**, giving positive-definite 12-by-12 covariance. Other
confounded parameters remain fixed.

Correlations are held fixed in this identifiable fit, not claimed to have
been jointly estimated. The generator registers them in the historical
native model and fixes their slots using TMB's parameter map. A separate
native joint tape removes only those map restrictions, retaining all other
constants. At each of two nonoptimal points it captures the 15-coordinate
joint gradient and Hessian, including **all six variability coordinates**,
at the same conditional random mode. These expectations are independent of
Julia. The main tape also captures marginal gradients, conditional modes,
joint scores/Hessians and reports.

The native optimum has marginal/joint objectives
`701.357391022803/691.997087999145`, maximum fixed gradient
`0.000563030085652`, and smallest covariance eigenvalue
`0.00000191821819133`. Estimated reference lengths are about `274.742` and
`725.974`, the growth coefficient is `0.178152`, and variability SDs are
`0.109556`, `0.0969534` and `0.313316`. Native working-scale covariance is
transformed with exact exponential Jacobians to retain an independent
six-growth-parameter natural-scale covariance/SE reference. Marginal
covariance is stable when halving the differencing step from `1e-4` to
`5e-5`. Native TMB AD supplies 2,216 report rows in the 32 common report-SE
families, including both fleets' growth-derived length compositions.

The historical native model omits the potentially large derived conversion
tensor by default, even when it uses that conversion for likelihoods.
The generator explicitly calls its existing
`ReportAgeToLengthConversionDerivedTensor(TRUE)` method before building
each tape, capturing 1,380 conversion values per fleet for comparison.
This changes reporting only; native numerical kernels and likelihoods
are unmodified. The `$` calls in the generator invoke historical Rcpp
module methods, whose lookup is not supported by `[[`.

Two fresh native-only processes produce byte-identical pointer-free
fixtures, MD5 `6dcd43437232cc0d704618e74be6923a`. Provenance retains historical
revision `1e5a64a8`, native DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`,
native R-source, input and generator hashes, R 4.6.2, TMB 1.9.21 and
optimizer controls (400 iterations/1,000 evaluations per attempt, up to
three restarts). Regenerate from the candidate root with the prepared
historical checkout/DLL and a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_growth_delta_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-growth-delta-new.rds
```

The real configuration test retains the earlier interpolation case and adds
the delta-method case. It compares optimized/nonoptimal objectives,
conditional modes, marginal/joint derivatives, complete covariance,
natural-scale growth estimates/SEs/covariance and all 32 common report-SE
families. Growth mean/SD/weight reports, the full derived conversion tensors,
conversion-usage flags and each likelihood component are checked explicitly.
Additional joint probes compare native gradients and Hessians in all six
variability coordinates, including the three correlations held constant in
the fit. The R-only fixture checks distinguish both routes and verify
covariance, transforms, conditional scores and Laplace placement; they are
not real-bridge evidence.

Fresh real R 4.6.2/Julia 1.10.10 execution with explicit Julia selection and
single-thread settings passes **1,053 assertions across ten optimized fits
and twenty nonoptimal points**, with no failures, errors or skips. The full
R backend regression file passes separately with its five opt-in bridge
tests skipped, including 18 new R-only fixture assertions that are not
counted as real-Julia evidence. The existing opt-in command in the N2
section and real-integration CI paths include this case. No production
optimizer/derivative code or numerical tolerances changed; existing P6
evidence is not invalidated, and this numerical gate is not a new
performance measurement.

## Independent proportion-female references (N7)

`native-proportion-female-oracle.rds` contains two native-generated,
five-year, 12-age, two-fleet assessments. One uses scalar proportion female
`0.37`; the other uses the nonuniform age vector
`c(0.21, 0.28, 0.35, 0.43, 0.52, 0.62, 0.7, 0.76, 0.81, 0.78, 0.69, 0.57)`.
Native catch/index expectations and integer largest-remainder composition
samples of 1,000 supply observations; multinomial likelihood sizes are also
1,000. Both cases jointly estimate four Logistic selectivity parameters,
survey catchability and recruitment level, with four coupled recruitment
random deviations: **six fixed and four random effects**, without added priors.

Female inputs remain **constant** in these identifiable fits. A scalar
female proportion scales spawning biomass and unfished spawning biomass
per recruit equally, cancelling from Beverton-Holt recruitment and the
catch/index likelihoods. Estimating that scalar here would introduce an
unidentifiable direction. The generator registers female coordinates in
the native model, fixes them through TMB's map for fitting, and removes only
those restrictions on separate joint derivative tapes. At two nonoptimal
points it captures 11-coordinate scalar and 22-coordinate per-age joint
gradients and Hessians at the same conditional random modes. These probes
do not establish fitted female estimates or female-parameter uncertainty.

Counterfactual reports isolate the biology's effect while holding all other
parameters and conditional modes fixed. Replacing scalar `0.37` with `0.61`
rescales spawning biomass but leaves recruitment and likelihood unchanged.
Reversing the age vector changes spawning biomass, recruitment and joint
likelihood: its native first-point likelihood change is about `-0.012916`,
and its maximum recruitment change exceeds 11,700. Independent R formulas
also reconstruct spawning biomass, unfished spawning biomass per recruit,
and Beverton-Holt recruitment with the plus group and recruitment deviations
directly from native truth inputs/reports.

The scalar native optimum has marginal/joint objectives
`697.880647744499/688.530397929101`, maximum fixed gradient
`0.000153333421787`, and smallest covariance eigenvalue
`0.000232081095699`. The per-age optimum has objectives
`697.878492408535/688.529857198377`, maximum fixed gradient
`0.000215991755489`, and smallest covariance eigenvalue
`0.000232715060159`. Both 10-by-10 covariance matrices are positive definite,
and marginal covariance is stable when halving the Hessian differencing
step from `1e-4` to `5e-5`. Native TMB AD supplies 2,216 report rows in the
32 common report-SE families, including spawning and recruitment uncertainty.
Constants have no fitted parameter SEs.

Historical native female JSON metadata omits the module ID and labels the
scalar with the first age. The generator preserves those original rows.
For semantic joins only, it recovers module ownership from exact registered
parameter IDs/names after checking input values at `1e-14`, and normalizes
the scalar's probe age to `NA`. No native numerical kernels, registered
values, likelihoods, derivatives or uncertainty expectations are repaired.

Two fresh native-only processes produce byte-identical pointer-free
fixtures, MD5 `a6ce5d1a9b02e496e5c0b64c05e0218a`. Provenance retains historical
revision `1e5a64a8`, native DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`,
native R-source/input hashes, generator MD5
`ea54f982121c1557ba964e9700e1c350`, R 4.6.2, TMB 1.9.21 and optimizer
controls (400 iterations/1,000 evaluations per attempt, up to three
restarts). Regenerate from the candidate root with the prepared historical
checkout/DLL and a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_proportion_female_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-proportion-female-new.rds
```

The real configuration test reverses female input age rows before
initialization and verifies scalar/per-age ownership, exact values, fixed
masks and unavailable female parameter SEs. It compares joint/marginal
objectives, conditional modes, derivatives, complete covariance, derived
estimates and all 32 common report-SE families. Additional comparisons cover
unfished spawning biomass, spawning biomass ratios, likelihood components,
all female-coordinate joint derivatives, and the changed-input feedback
reports. The existing N2 opt-in command and real-integration CI paths
include both cases. R-only formula/fixture checks are not bridge evidence.

Fresh real R 4.6.2/Julia 1.10.10 execution with explicit Julia selection
and single-thread settings passes **1,331 assertions across twelve optimized
fits and twenty-four nonoptimal points**, with no failures, errors or skips.
The full R backend regression file passes separately with its five opt-in
bridge tests skipped, including 24 new R-only formula/fixture assertions
that are not counted as real-Julia evidence. No production optimizer/
derivative code or numerical tolerances changed; existing P6 evidence is
not invalidated. This numerical gate is not a new performance measurement.

## Independent heterogeneous observation reference (N8)

`native-heterogeneous-observation-oracle.rds` adds a five-year, 12-age,
two-fleet assessment with fishing length bins `seq(0, 1100, 100)` and survey
bins `c(0, 150, 300, 450, 600, 750, 900, 1100)`: **12 versus eight bins**,
embedded in a 15-bin union. The fishing fleet has age and length compositions,
catch and an index; the survey has length compositions and an index but
no age observations. Growth is fixed VonBertalanffySchnute with two-reference-age
SD interpolation. Both fleets use growth-derived conversion, not a supplied
conversion matrix. Native-generated compositions use deterministic integer
largest-remainder samples and multinomial likelihood sizes of 1,000.

Catch and survey index use normal observations; fishing index uses lognormal
observations. Scales vary by modeled year, with small deterministic residuals
in the generating observations. This follows the historical high-level
interface's supported granularity: **one family per fleet/data stream, with
per-cell scales**, not mixed normal/lognormal families within one native
stream. Julia's separate mixed-family serialization checks are not native
numerical parity evidence.

The data omit fishing catch in year two, age compositions in year three,
fishing length compositions in year two and survey length compositions in
year four. Explicit `-999` indices mark fishing year three and survey year
four. Those observations have no uncertainty formula; omitted rows are
completed by `FIMSFrame`. The historical native missing-value contract uses
`-999`, not arbitrary `NA` observed values. The fixture preserves supplied
data and the completed native frame. Independent R normal, lognormal and
multinomial row densities reconstruct each native joint objective, including
its Gaussian recruitment process. All six missing stream/year contributions
are exactly zero.

The identifiable fit estimates four Logistic selectivity parameters, two
catchabilities and recruitment level with four coupled random recruitment
deviations: **seven fixed and four random effects**, without added priors.
The native marginal/joint objectives are
`238.331326865617/230.534059899415`, maximum fixed gradient is
`0.000107837782709`, and the smallest covariance eigenvalue is
`0.000246569205520`. Its positive-definite 11-by-11 covariance is stable
when halving the marginal Hessian differencing step from `1e-4` to `5e-5`.
Native TMB AD supplies **1,696 derived rows in all 32 common report-SE
families**, retaining survey age-composition quantities despite absent
age observations.

Two fresh native-only processes produce byte-identical pointer-free fixtures,
MD5 `e11365ca00628d3f7eac6aff7e3877e1`. Provenance retains historical revision
`1e5a64a8`, DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`, native R-source/
input hashes, generator MD5 `9187e213307218476ac343c54a848916`,
R 4.6.2, TMB 1.9.21 and optimizer controls (400 iterations/1,000 evaluations
per attempt, up to three restarts). Neither Julia output nor modified native
sources construct or repair expectations. Regenerate from the candidate root
with the prepared historical checkout/DLL and a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_heterogeneous_observation_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-heterogeneous-observation-new.rds
```

The real gate exposed two production gaps. Heterogeneous growth conversions
previously constructed separate population size grids for each fleet, altering
the native smoothing/normalization convention. They now use one biological
grid spanning the minimum fleet lower edge and maximum fleet upper edge,
then rebin to each fleet. The equal-bin branch is unchanged. R adapters
previously leaked global structural-zero bins into public length reports,
labels and SE rows and omitted unobserved age-composition estimates. They now
select each fleet's bin indices consistently for values, observations and
uncertainty while retaining unobserved derived quantities. Global internal
tensors remain padded. A standalone independent Gaussian-CDF/rebin oracle
checks the shared grid, including a valid zero-length-bin layout.

Fresh real R 4.6.2/Julia 1.10.10 execution with explicit Julia selection and
single-thread settings passes **1,640 assertions across thirteen fresh
optimized fits and twenty-six nonoptimal points**, with no failures, errors
or skips. Comparisons include objectives, conditional modes, gradients/
Hessians, complete covariance, every derived estimate/SE family, exact bin
labels/counts, configured per-cell scales and families, all 30 observation
row densities and the six zero missing contributions at the optimum and
both nonoptimal points. Likelihood components align by fleet/label, not native
registration order, which places index before catch for a fleet with both.

The standalone Julia suite and full R backend regression file pass separately.
The latter skips five opt-in bridge tests and includes 113 new independent
R fixture assertions, not counted as real-Julia evidence. The existing N2
opt-in command and integration CI paths include the new case. Numerical
tolerances are unchanged. This is numerical validation, not a fresh full-fit
performance measurement; final-candidate release checks remain required.

## Independent recruitment-process reference (N9)

`native-recruitment-process-oracle.rds` contains four independent native
EWAA/two-fleet configurations: normal and lognormal densities in each of
the `log_devs` and `log_r` process layouts. Each fit jointly estimates four
Logistic selectivity parameters, survey catchability and recruitment level,
with four recruitment random effects and fixed process SD `0.25`. Observations
come from native reports; compositions use integer largest-remainder samples
of 1,000. No Julia evaluation or added priors construct these expectations.

Two historical limitations require explicit treatment rather than silently
claiming high-level support:

* `initialize_modules.R` hard-codes `family = gaussian()` when initializing
  recruitment processes, ignoring the supplied distribution column. The
  generator temporarily replaces the namespace's distribution initializer
  with a wrapper selecting the **existing native** normal/lognormal
  constructor, restoring the original on exit. No historical source or
  numerical implementation is changed. These are integrated native
  model/density comparisons, not evidence that the unadapted historical
  high-level initializer honors lognormal configuration.
* Historical recruitment JSON omits `log_r`. The fixture retains the original
  recruitment metadata and recovers its four semantic rows from registered
  native parameter IDs, exact checked input values and supplied year labels.
  Native TMB still supplies their estimates, gradients, Hessians and
  covariance; synthetic metadata does not generate numerical expectations.

For random effects, native lognormal density is
`dnorm(log(value), expected, sd, log = TRUE)`, **without a Jacobian**.
In `log_devs` mode, `expected` is zero and realized recruitment is
stock-recruit mean times `exp(log_devs)`. In `log_r` mode, `expected` is
the log Beverton-Holt stock-recruit mean and realized recruitment is
`exp(log_r)`. Consequently the lognormal `log_r` process evaluates
`log(log_r)`, not `log_r`, in the density. Positive raw process coordinates
are required. The fixture deliberately gives this last case a small
stock-recruit level with million-scale realized recruitment, exposing the
historical distinction rather than relabeling it as an ordinary Gaussian
log-recruitment process.

Independent R normal/lognormal/multinomial observation densities and the
stock-recruit formula reconstruct native process components and joint
objectives at both nonoptimal points and the optimum. Omitting the Jacobian
is checked separately from the integrated native comparisons. Component
comparisons align by fleet/label rather than relying on registration order.

| Case | Native marginal objective | Native joint objective |
| --- | ---: | ---: |
| `Recruitment-log_devs-Dnorm` | 699.131172271533 | 689.7562898189722 |
| `Recruitment-log_devs-Dlnorm` | 691.9400188681598 | 681.7317356292543 |
| `Recruitment-log_r-Dnorm` | 694.8880024038787 | 685.5579180689369 |
| `Recruitment-log_r-Dlnorm` | 694.5445415142585 | 685.2706905606393 |

All four native fits converge with maximum fixed gradients below `1e-3`.
Their complete 10-by-10 covariances are positive definite and stable when
halving marginal Hessian differencing steps from `1e-4` to `5e-5`. Each
contains 2,216 derived rows in all 32 common report-SE families. Two fresh
native-only processes reproduce the pointer-free fixture byte-identically:
MD5 `acc4ce8659e8d8b8cc4644ada469bca1`. Provenance retains historical revision
`1e5a64a8`, DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`, native source/input
hashes, generator MD5 `b3dd787a975fea3ba9f984607a1fba75`, R 4.6.2 and
TMB 1.9.21. Regenerate from the candidate root using a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_recruitment_process_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-recruitment-process-new.rds
Get-FileHash tests\testthat\fixtures\native-recruitment-process-oracle.rds,C:\benchmarks\native-recruitment-process-new.rds -Algorithm MD5
```

The generator also records the unadapted historical Ricker initialization
failure, `object 'RickerRecruitment' not found`, and checks that the historical
namespace exports no Ricker symbols. The user explicitly chose to reject
Ricker in the supported R fitting interface while retaining the standalone
Julia formula as experimental. R initialization now errors clearly rather
than choosing Ricker or silently routing it through Beverton-Holt. No Ricker
numerical parity or supported R fitting is claimed.

The targeted real R 4.6.2/Julia 1.10.10 gate passes 787 assertions across the
four new fits and two retained random-prior controls. The full configuration
gate passes **2,224 assertions across seventeen fresh fits and thirty-four
nonoptimal points**, without failures, errors or skips. It compares joint/
marginal objectives, conditional modes, gradients/Hessians, estimates,
complete covariance, all derived estimates/SEs, recruitment feedback and
independently reconstructed process/observation likelihood components.
Existing numerical tolerances are unchanged. The separate R backend file
and standalone Julia suite pass; five disabled opt-in R bridge tests are not
counted as real execution evidence. Existing integration CI paths include
these cases; no remote CI was monitored. This is numerical validation, not
a final-candidate full-fit performance measurement or migration completion.

## Independent sequential joint profile (W1)

`native-joint-profile-oracle.rds` extends the existing
`EWAA-joint-priors` configuration, not the single-fixed-effect diagnostic
example. It contains a fresh unrestricted native fit with six fixed effects
and four coupled recruitment random effects, plus three native constrained
fits. The profiled `Recruitment/log_rzero` values are the unrestricted
native optimum plus `-0.1`, `0` and `0.1`. At each point, TMB maps that
coordinate to a constant and genuinely re-estimates five nuisance fixed
effects (four Logistic selectivity parameters and survey catchability) and
all four random effects from the original starting parameters.

All six existing normal/lognormal fixed-effect priors are retained, including
the prior on the held recruitment level. The historical native initializer
has no `priors` argument; independent R densities and analytic scores augment
its native marginal objective as in the earlier fixed-prior configuration
reference. These fixed-only priors do not change the conditional modes at
identical fixed coordinates. Native TMB supplies the likelihood, conditional
random modes and AD report derivatives. The augmented marginal Hessian is
passed to native `sdreport` for complete fixed/random covariance and report
SEs. Both the unrestricted 10-by-10 and constrained 9-by-9 covariances are
positive definite and stable when halving Hessian differencing steps from
`1e-4` to `5e-5`. Each fit retains 2,216 derived rows in all 32 common SE
families. No Julia output, modified historical sources or new compilation
construct these expectations.

| Held `log_rzero` | Native marginal objective | Native joint objective |
| ---: | ---: | ---: |
| 13.79574128950626 | 556.2630354915950 | 549.7380346672288 |
| 13.89574128950626 | 556.0440784561189 | 549.5074622007832 |
| 13.99574128950626 | 556.2604254234719 | 549.7123822360503 |

The unrestricted native marginal optimum is `556.0440784570897`. All native
fits converge with fixed gradients below `1e-3` and conditional random scores
below `1e-6`. Between the grid endpoints, nuisance fixed estimates change by
up to `0.01856947` and random effects by `0.1741368`, so this is not a
fixed-point evaluation masquerading as a profile. Native/prior components
sum to the joint objective; the random-curvature Laplace adjustment recovers
the distinct marginal objective.

Two fresh native-only processes produce byte-identical pointer-free
fixtures, MD5 `aa12be8c0063adc35a606ccc954ea1ed`. Provenance retains historical
revision `1e5a64a8`, native DLL MD5 `7791104ab1295dcec1725062eb5f1f0a`,
source/input hashes, generator MD5 `19b27777f79bad2ca2bca8e0db5519e9`,
R 4.6.2, TMB 1.9.21 and optimizer controls (400 iterations/1,000 evaluations,
up to three restarts). Generate from the candidate root in fresh R with the
preserved historical checkout/DLL and a **new output path**:

```powershell
$env:LC_ALL = 'C'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_joint_profile_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-joint-profile-new.rds
Get-FileHash tests\testthat\fixtures\native-joint-profile-oracle.rds,C:\benchmarks\native-joint-profile-new.rds -Algorithm MD5
```

The regression `real Julia sequential joint profile matches native reoptimization`
uses the actual `run_fims_likelihood(n_cores = 1)` workflow at the exact
native grid. Separate real direct refits expose convergence and uncertainty
not returned by the profile interface; their complete estimate tables must
match the public profile at `1e-8`. Native comparisons retain optimized
objective `1e-6` and estimate/covariance/SE `1e-4` tolerances. The regression
checks the constant held input/estimate, changing fixed/random nuisance
estimates, all six independently reconstructed prior densities, component
sums and the location of the marginal profile minimum within grid resolution.
Run it through the existing N2 opt-in backend regression command above.
No mocked bridge or standalone formula is counted as real workflow evidence.
Asymmetric offsets spanning zero are valid even if no grid offset is exactly
zero; the range-warning condition now checks the range rather than membership.

Real R 4.6.2/Julia 1.10.10 execution passes **371 assertions** without
failures, errors or skips. This runs seven real fits: one unrestricted base,
three public sequential profile refits and three independent direct refits
for diagnostics. All profile refits converge with positive-definite
uncertainty; direct-refit gradients are below `1.5e-10`. The largest marginal
objective difference from native is `2.4e-9`. The full public profile has
7,215 estimate/component rows and its minimum is the center grid point,
matching native within the `0.1` grid resolution. Complete covariance and
all 32 derived estimate/SE families pass the existing tolerances.

Full-precision actual Julia outputs, the complete public profile and direct
refit diagnostics are saved in the session's `w1-real-profile-output.rds`
(MD5 `735d655bcd2610525825ccca2fecbf9e`). The session also retains
`w1-real-gate.R`, its R sampling profile, raw/results RDS and direct-runner
logs: `w1-direct-4.log`/`6.log` (native captures), `9.log` (reproduction),
`10.log` (passing real gate), `7.log` (separate R backend regressions,
six disabled opt-in skips) and `13.log` (actual-output consistency).
The shell and terminal remained unresponsive after restarting the app;
a temporary session-only runner launched Rscript/Git directly with
`shell: false`. This changes execution transport, not models or assertions.
The R-only checks and disabled tests are not counted as real bridge evidence.
No remote CI was monitored. This sequential gate does not close W2's
two-worker case, final-candidate performance checks or the overall migration.

## Installed two-worker joint profile (W2)

The regression `real Julia joint profile matches sequential output in two
installed workers` uses the unchanged W1 fixture and exact three-point grid.
It fits a fresh unrestricted six-fixed/four-random base, runs the public
sequential profile, then runs the same public profile with `n_cores = 2`.
Each real constrained worker fit re-estimates five nuisance fixed effects
and four random effects, retaining all six priors. Complete public outputs,
including all estimate/component rows and uncertainty, must agree at `1e-8`.
Worker joint/marginal objectives, convergence, positive-definite uncertainty,
active estimates/SEs and full covariance are also checked directly against
the independent native reference at the unchanged W1 tolerances.

Install the candidate in an isolated R library and start fresh R loading
that installation, not `pkgload::load_all()`. The regression intentionally
skips a source-loaded parent. Create the empty library directory first.
With `FIMS_RUN_JULIA_INTEGRATION=true`, the backend regression file can be
run against the installed namespace:

```powershell
& 'C:\Program Files\R\R-4.6.2\bin\x64\R.exe' CMD INSTALL --no-multiarch --library=C:\benchmarks\w2-library .
$env:R_LIBS = 'C:\benchmarks\w2-library'
$env:FIMS_RUN_JULIA_INTEGRATION = 'true'
$env:JULIA_HOME = 'C:\path\to\julia\bin'
$env:JULIA_BINDIR = $env:JULIA_HOME
$env:LC_ALL = 'C'
$env:JULIA_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla -e 'library(FIMS); testthat::test_file("tests/testthat/test-julia-backend.R", package = "FIMS", reporter = "summary", load_helpers = FALSE, stop_on_failure = TRUE)'
```

Other opt-in real tests in that file also run; the retained W2 driver selects
only the named regression.
Both workers are prepared in the same multisession pool that the public
workflow uses. Entry/exit tracing on `run_modified_pars_fims` writes
pointer-free call/result records, without replacing the function, fitting
or bridge. Every actual fit records its PID, installed package path and
hashes of `DESCRIPTION`, both compiled R databases, `objective.jl` and
`optimizer.jl`. The three completed calls must span both distinct worker
PIDs and match the parent's installed candidate, not merely a setup probe.
Worker sampling profiles begin before the real calls.

A separate two-worker pool receives a genuinely invalid prior standard
deviation. Trace records prove that the error arises inside a worker's real
refit initialization. The error must propagate to the caller; after both
success and failure, the future plan is sequential and worker socket
connections are closed. A subsequent complete sequential profile must
recover the original output. No numerical mock or relaxed tolerance closes
this gate.

Real installed-candidate execution on Windows, R 4.6.2, Julia 1.10.10,
future 1.70.0 and parallelly 1.47.0 passes **107 assertions**, with no
failures, errors or skips. This includes the regression plus driver checks
against the complete saved W1 output and OS worker liveness. Ten real fits
run: one base, three sequential points, three worker points and three
sequential recovery points. Two additional worker initialization attempts
reject the invalid prior, not a mocked solver error. Workers 20216 and 35552
perform the three actual fits from the isolated `w2-library/FIMS`
installation; workers 30044 and 31276 exercise the error path. All four
processes are confirmed stopped after cleanup.

The complete 7,215-row parallel, fresh sequential, recovery and saved W1
profiles agree at `1e-8`; the largest sequential/parallel estimate or SE
difference is exactly zero. Native marginal objectives differ by at most
`2.4e-9`, and worker-fit maximum gradients are below `1.5e-10`, with valid
positive-definite uncertainty. Full-precision profiles, worker
provenance/diagnostics and liveness results are retained in the session's
`w2-real-profile-output.rds`, MD5 `f4923a77b282dd059eabf1609b2de975`.
The session also retains `w2-real-gate.R` (MD5
`ba833ed1a52b8867c6594444f4574fec`), parent/four-worker R sampling profiles,
raw/result RDS and direct-runner logs `w2-direct-7.log` (installation),
`9.log` (real gate), `10.log` (separate R backend regressions with seven
disabled opt-in skips) and `20.log` (actual-output consistency).

**Known upstream diagnostic:** after the passing test, R's garbage
collector reports closing one unused error-cancellation socket. The
FIMS-free future/furrr reproduction in `w2-direct-19.log` produces the
same diagnostic on a worker error, but not on success; `18.log` also
verifies both pools' processes are dead. The warning is not suppressed or
counted as a numerical test success. The connection table returns to its
original state and no worker process remains; error propagation and the
subsequent real profile recovery pass. This does not establish a
warning-free upstream future cancellation implementation.

One-time Julia preparation for this new installed path took 1,295 seconds
of precompilation before fitting; it is retained in the real-gate log.
This shared-host workflow run is not a new P6/final-candidate performance
measurement, a cross-platform gate or migration completion. No remote CI
was monitored.

## Full-model retrospective peels (W3)

`native-retrospective-oracle.rds` contains independent historical native fits
with zero and one terminal observation year removed. The inputs are the exact
P3/P6 full-precision starting parameters and estimation masks, not reset default
parameters. The base has 30 observation years, 49 fixed and 29 random effects;
the true peel has 29 years, 48 fixed and 28 random effects. Both have 12 ages
and two fleets. Complete active covariance and all 32 common native derived
estimate/SE families are retained.

The producer `data-raw/generate_native_retrospective_oracle.R` runs in a fresh
historical native process with Julia disabled. It constructs shortened inputs
independently, without calling the candidate retrospective helper. All
observations, including catch, end at the peeled terminal year. Annual fishing
mortality, natural mortality and recruitment-deviation rows are shortened;
weights retain one additional biological year and static conversion rows remain.
It reuses the established native covariance/full-precision extraction helper,
records source/DLL/input/producer hashes and rejects pointers or machine-local
paths in the portable output. The historical numerical sources and DLL are
unchanged.

The native optimizer retains 400/1,000 iteration/evaluation limits and three
restarts. The first three calls polish with relative objective/singularity
tolerances of `1e-12`/`1e-15`; the final restart confirms convergence using
the original stopping controls. Each point records all four control lists.
This changes optimizer arguments through entry tracing, not native numerical
sources or returned convergence codes. Simply tightening every call produced
native singular/false-convergence diagnostics; those attempts were rejected.
The default native stop left gradients around `3.6e-4`/`2.3e-4`: individual fit and report
comparisons passed, but subtraction in the spawning-biomass Mohn's-rho contrast
amplified that residual optimization error beyond the existing `1e-4` relative
comparison. Improving native reference accuracy resolves the contrast; no
comparison tolerance or Julia numerical implementation is changed.

Two fresh final native captures are byte-identical (fixture MD5
`fcf037bc69082b74f9f3f5a731b02832`). Both peels return convergence code zero
and positive-definite complete covariance; maximum gradients are
`3.28279843468948e-5` and `4.533352126046e-5`. The rejected captures and
native-only optimizer probes remain in the session evidence.

The full reference has no parameter priors (`NULL`), so full native prior
comparison is structurally inapplicable. Separate focused layout regressions
use real prior serialization to check global, timed fixed-effect and timed
random-effect priors. Legitimate terminal-year priors are removed, retained
targets remain, and invalid original targets still error rather than being
silently discarded. Their final fitting call is mocked only for inspecting
the layouts; these checks are not counted as real numerical comparisons.

The real regression uses the public `run_fims_retrospective(n_cores = 1)`
workflow. Exit tracing retains the actual two returned fit objects for
diagnostics without replacing fitting or the bridge, or adding duplicate
diagnostic fits. It checks exact inputs/starts, shortened serialized dimensions,
joint/marginal objectives, convergence/gradients, positive-definite uncertainty,
complete covariance, all 32 derived estimate/SE families, likelihood sums,
complete public estimate tables and year labels. Spawning-biomass and recruitment
Mohn's rho are independently reconstructed from native terminal-year values.
Optimized objective `1e-6`, estimate/covariance/SE/contrast `1e-4`, and public
output `1e-8` comparisons are unchanged.

Reproduce the native fixture in a new output file using the separately
preserved historical checkout:

```powershell
$env:LC_ALL = 'C'
$env:JULIA_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$env:OMP_NUM_THREADS = '1'
$env:MKL_NUM_THREADS = '1'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_retrospective_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-retrospective-new.rds
Get-FileHash tests\testthat\fixtures\native-retrospective-oracle.rds,C:\benchmarks\native-retrospective-new.rds -Algorithm MD5
```

Real Windows x64, R 4.6.2/Julia 1.10.10 execution passes **187 assertions**
without failures, errors, warnings or skips. This is the actual public
zero/one-year retrospective with two complete fits, not saved-fit evaluation
or mocked numerical execution. Both converge with positive-definite complete
covariance; maximum gradients are below `9.8e-10`. Maximum absolute native
differences are `1.23e-9` for the marginal objective and `4.60e-7` for the
joint objective. Active estimates, covariance and all 32 report-SE families
pass the existing `1e-4` comparisons. Native-derived spawning-biomass and
recruitment Mohn's-rho relative differences are `4.89e-5` and `1.43e-5`,
respectively, below the unchanged `1e-4` threshold.

The public output contains 27,485 rows across both peels; all year/fleet/age
labels in the 25,747 common native derived rows match. The complete public
tables agree with the captured actual fit tables at `1e-8`. The separate
R backend regression file passes 728 assertions with eight explicitly
disabled opt-in tests. After installing the final native fixture, its
32 consistency checks plus the 26 new layout/input checks pass again.
Those R-only checks and disabled tests are not counted as real bridge evidence.
The older coarse retrospective regression now compares each peel's own
terminal year (31/30), rather than expecting both to end at year 31, using
the same native-reference data and full-precision starts.
Its ten output assertions also pass against the saved actual public result;
that check does not claim a new execution of its two-worker fitting setup.

Full-precision actual outputs, complete covariance, original parameter layouts
and diagnostics are retained in this session's
`w3-final-retrospective-output.rds` (pointer-free, MD5
`9e92a634d3f532b1f1830322abb81aaa`). The session also retains
`w3-real-gate.R` (MD5 `8a42bcfce38030121aab8ddcd4ac29a0`),
`w3-wait-final-gate.R`, `w3-core-gate.R`, `w3-verify-output.R`,
native/per-peel snapshots, native and candidate R sampling profiles,
`w3-final-julia-profile` and machine-readable raw/results/verification RDS.
Direct-runner logs `w3-direct-27.log`/`28.log` are the final independent
native captures, `30.log` is the passing real gate, `32.log` verifies
byte reproduction and the 58 focused checks, and `35.log` verifies
actual outputs, positive covariance, hashes and pointer-free artifacts.
`12.log` is the separate R backend file; `34.log` demonstrates sampling
snapshots persisted while the real workflow was still running.
`37.log` checks the legacy output assertions against the actual saved result.

R sampling starts before loading the candidate. The final driver traces
bridge entry only to add the existing `diagnostic_file` configuration field,
enabling live optimizer checkpoints and the existing Julia sampler's
30-second safe-point snapshots. All starts, numerical controls, fitting
functions and bridge evaluation remain real and unchanged. Fourteen Julia
sampling snapshots are retained; profile writing alone took 33.218 seconds.
The resulting complete public output and point diagnostics/covariance also
match the initial actual execution at `1e-8`, verifying that diagnostic
instrumentation did not alter results. These shared-host profiled runs are
not a matched P6/final-candidate performance measurement or a cross-platform
result. No remote CI was monitored; the migration remains incomplete.

## Full-model five-year projections (W4)

`native-projection-oracle.rds` is an independent historical native reference
for conditional point forecasts, generated by
`data-raw/generate_native_projection_oracle.R`. Two fresh captures reproduce
byte-for-byte (MD5 `b0a6e75c6e2295d8469de33384b21c1a`).
The producer loads only the preserved native checkout and DLL (MD5
`7791104ab1295dcec1725062eb5f1f0a`), never Julia. It records native R-source,
input-fixture, generator and benchmark-helper hashes, runtime versions,
thread settings and the public workflow. No native numerical source was
changed, and the fixture is pointer-free.

The shared starting point is the full-precision fitted native reference
already used by P3/P6: 30 historical years, 12 ages, two fleets, age and length
observations in both fleets, 23 length bins and static age-to-length conversion.
The original 29 recruitment modes are evaluated as fixed coordinates alongside
the 49 original fixed effects. `optimize=FALSE, get_sd=FALSE` holds this joint
point unchanged in both backends; it does not perform a new fit, integrate
random effects, or calculate forecast uncertainty. Process metadata is retained.
This explicit fixed-coordinate evaluation avoids a hidden native conditional
mode solve when comparing deterministic point forecasts.

A missing catch anchor extends the observation horizon to year 35. Terminal
natural mortality is carried forward, and the existing year-31 biological
weights are repeated through year 36. Historical rows and static conversions
are retained. Missing uncertainty formulas carry forward within each
observation stream. Five future recruitment deviations are zero and constant;
future fishing mortality in `fleet1` is explicitly 0.1 or 0.5 and constant.
The survey configuration is otherwise unchanged. Each scenario adds 75 annual
parameter rows without adding an estimated coordinate. Both historical and
forecast inputs use the real public `FIMSFrame()`, `initialize_fims()` and
`fit_fims()` workflow.

**Observation and process likelihoods are distinguished.** All forecast catch,
index, age and length observations serialize as `-999`. Every observation
likelihood component is unchanged from the 30-year baseline, and forecast
composition row log-likelihoods are zero. However, the historical native
process distribution includes constant recruitment coordinates
even when their distribution fields are omitted. Its initializer warns about
this and the potential bias in `log_sd` if the extended model is refitted.
The five additional normal terms are independently evaluated with R's
`dnorm(0, 0, exp(log_sd), log=TRUE)` and explain the entire joint-objective
change, approximately `-1.032075197015`. This existing behavior is preserved,
not silently removed or misreported as missing-observation likelihood leakage.
No historical parameter is re-estimated here, so those terms do not change
the point forecasts. The projection vignette now explicitly notes this caveat.

Real Windows x64, R 4.6.2/Julia 1.10.10 execution passes **390 assertions**
for the full baseline and two forecasts, with no failures, errors, warnings
or skips. All 41 canonical native report fields are compared at the unchanged
deterministic tolerance `1e-8`, including empty, inapplicable EWAA growth
outputs. The seven native likelihood components match separately after
ordering. Maximum absolute differences are `4.55e-13` in joint objectives
and `2.33e-9` across report values. The uninstrumented complete
`test-projections-looped.R` also passes **427 assertions**: the existing small
projection/simulation check, 27 native layout/provenance checks and the 390
full-model checks. This is actual bridge execution, not numerical mocks.

| Scenario | Future fishing mortality | Year-36 spawning biomass | Year-31 catch numbers |
| --- | ---: | ---: | ---: |
| Low | 0.1 | 3432.600329923587 | 118251.5062467117 |
| High | 0.5 | 1166.547599649731 | 519220.9026333622 |

Both scenario joint objectives are `3163.8042945153697`; the baseline is
`3164.8363697123846`. The comparisons verify 36 biological years, 35 fleet
years, 12-age and 23-length shapes, two-fleet arrays and public year/age/bin
keys. Each scenario exposes 16,289 public rows, versus 13,974 for the baseline.
The first 31 biological states are unchanged, lower fishing leaves more
terminal biomass, and higher fishing increases the first forecast catch.
These are supported point-forecast checks, not a projection-refit,
projection-uncertainty, performance or cross-platform gate.

Reproduce the native capture from the candidate root in fresh R, with the
preserved historical checkout and single-thread environment used by the
other native generators:

```powershell
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_projection_oracle.R C:\benchmarks\native-oracle C:\benchmarks\native-projection-new.rds
Get-FileHash tests\testthat\fixtures\native-projection-oracle.rds,C:\benchmarks\native-projection-new.rds -Algorithm MD5
$env:FIMS_RUN_JULIA_INTEGRATION = 'true'
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla -e 'pkgload::load_all(compile=FALSE, quiet=TRUE, helpers=FALSE); testthat::test_file("tests/testthat/test-projections-looped.R", reporter="summary", load_helpers=FALSE, stop_on_failure=TRUE)'
```

The session preserves complete pointer-free actual results in
`w4-real-output.rds` (MD5 `1af81bc2a88b7569b3a1706cc3d04997`), the driver
`w4-real-gate.R` (MD5 `7dfb5b423325dfa22d2550b74c4eafb2`),
`w4-projection-file-gate.R`, `w4-verify-output.R`, both final native captures
and per-point snapshots, native/candidate R profiles, live progress,
machine-readable results and `w4-output-verification.rds`.
Logs `w4-direct-9.log`/`10.log` capture the final independent native runs,
`12.log` the profiled real gate, `21.log` the final uninstrumented complete test
file, and `14.log`/`16.log` byte reproduction, pointer-free outputs and metrics.

R profiling starts before loading the candidate. Progress records each actual
point evaluation. The existing Julia profiler writes five safe-point snapshots
(start, three evaluations, finish), with 7.970 seconds of compilation,
0.381 seconds of recompilation and 5.159 seconds spent writing snapshots.
These point evaluations finish too quickly to need periodic optimizer
checkpoints; no optimizer runs in this gate. A separate complete-file execution
passes without diagnostic tracing. The profiled driver takes about 90 seconds
including bridge startup, preparation, output adaptation and profiling; this
is not matched full-fit performance evidence. No remote CI was monitored,
and the migration remains incomplete.

## Real-fit conditional observation simulation (W5)

**Explicit compatibility decision:** during W5, the user selected
"Approve the conditional-observation Julia contract". The retained interface
draws observations using R's RNG, conditional on supplied fixed effects and
conditionally optimized random-effect modes. It does not sample random
effects or priors. `complete = FALSE` returns available `observed_*` arrays;
`complete = TRUE` adds raw Julia report arrays at the conditioning point,
not reports recalculated from the generated data. Arrays retain serialized
year/bin/fleet dimensions and missing/padded values.

This decision is not a claim that native simulation already had this behavior.
`data-raw/generate_native_simulation_contract.R` captures the actual historical
public API without changing sources or enabling hidden flags. Two fresh
captures reproduce byte-for-byte; `native-simulation-contract.rds` has MD5
`0095503ac65e825909a80079f1cb83b1`, with native DLL MD5
`7791104ab1295dcec1725062eb5f1f0a`. The reference records input/generator/source
hashes, R/TMB versions, default arguments, parameter lengths and report values.
The six-fixed/four-random objective demonstrates that native `simulate()`:

- consumes no RNG draws and returns identical values under distinct seeds;
- returns deterministic reports, with no `observed_*` arrays;
- returns the same result with `complete = TRUE`, since FIMS uses empty TMB data;
- accepts the full ten-coordinate vector, including random modes, and rejects
  the six-coordinate fixed-only vector with `Wrong parameter length.`;
- responds to changed full parameters exactly like its deterministic report.

The source explains the observations: density `simulate_flag` defaults to
false, is not exposed by the public initializer, and multinomial simulation
is commented out. There is therefore no missing public native random-effect
sampler to port. The approved Julia observation-draw interface intentionally
does not reproduce native's report-only no-op or full-vector calling convention.
Use objective `report()` for deterministic, adapted report layouts.

W5 fixes an actual simulation bug: padding outside a fleet's own length bins
was treated as missing data inside the composition row, causing valid
heterogeneous rows to be left unchanged. Length simulation now uses the
existing `julia_fleet_length_indices()` mapping, draws only active bins and
preserves padding. Fleets with no length coverage are skipped. The focused
four-assertion test demonstrates two zero-variance failures before the fix
and passes afterward, including a third fleet with no length bins.

The real regression starts a fresh heterogeneous-observation fit with seven
fixed and four random effects, fixed-effect priors, missing years, fishing
age/length observations, survey length-only coverage and unequal 12/8 length
bins. Normal and lognormal streams have nonzero, year-specific scales.
Every one of 256 public simulation calls evaluates the real conditional
objective; no numerical mocks or direct helper substitution are used.
The checks cover array dimensions, every missing/padded element, integer
multinomial totals, seed reproducibility and advancement, `complete`,
invalid arguments, changed fixed effects, and unchanged stored fit state.

Scalar draws are standardized on the appropriate normal/log scale. Their
means must be within six standard errors of zero, and their variances must
fall inside the chi-squared interval with tail probabilities `5e-7`.
For every observed composition row, the largest-probability bin is checked
against its binomial marginal mean and variance. Six-standard-error bounds
use the exact binomial fourth central moment for the sample-variance standard
error. These are distribution checks, not equality of cross-backend RNG draws.
The changed-catchability check follows the configured normal/lognormal family
and verifies that sampling centers move with the recomputed conditional report.

**Verified result:** Windows x64, R 4.6.2/Julia 1.10.10, one Julia/BLAS
thread. The real-fit test passes **98 assertions**, without R failures,
errors, warnings or skips. The fit converges with marginal objective
`238.33132686541074`, joint objective `230.53405996448038` and maximum
absolute gradient `4.618003545536764e-9`; the independent native optimized
objective passes its unchanged `1e-6` comparison. `get_sd = FALSE`: this
simulation gate makes no new uncertainty claim.

| Standardized scalar residuals | Count | Mean | Sample variance |
| --- | ---: | ---: | ---: |
| Normal | 2,048 | -0.024959986876 | 0.984882607965 |
| Lognormal, on log scale | 1,024 | -0.000599049901 | 0.975146422549 |

All 12 observed composition rows pass: maximum mean and variance discrepancies
are 1.46410 and 2.23610 standard errors, respectively, against limits of six.
Draw shapes are catch/index `5 x 2`, age `5 x 12 x 2`, and length
`5 x 15 x 2`, preserving the unequal fleet coverage. Changed catchability
also changes conditionally recomputed population states, not just draw noise.
There are 263 real conditional-objective evaluations in total.

The initial Julia curvature preconditioner reports that its starting-point
joint curvature is not finite and positive definite; the supported outer
L-BFGS path proceeds without that preconditioner. This warning is retained
in stderr, not hidden by the R reporter's zero-warning count. Final convergence
and gradient checks pass. An earlier run passed 94/95 checks; its sole failure
was a test-only assumption that the survey index was lognormal. Correcting
the paired comparison to respect the configured normal survey did not change
the production sampler, reference or tolerances. The failed run is retained
separately as `w5-first-*`.

The complete R backend file separately passes **740 assertions**, with no
failures, errors or warnings and nine explicit integration skips. That
R-only run is not the real-fit evidence. Native contract assertions and the
focused padding regression are included in those 740 assertions.
The profiled real process takes 240.48 seconds, including startup; its selected
test takes 207.25 seconds. Six Julia snapshots (start, four in-run snapshots,
and completion) and the R profile remain available; snapshot writes take
35.56 seconds within the elapsed time.
These shared-host diagnostic timings are not matched performance evidence.

Session `a506d76e-0b35-440b-909a-920363b92262/files` retains
`w5-real-output.rds` (MD5 `8d853728796b11545b4830078dd7b65a`), all 256
actual draws, original/changed conditional reports, scalar/composition metrics,
optimizer/gradient output and the pointer-free verification record
`w5-output-verification.rds`. Driver `w5-real-gate.R` has MD5
`29dace58790b282966e649b70fa3441d`. Raw/results RDS, native captures,
`w5-real-gate.Rprof`, optimizer/progress files and `w5-julia-profile`
retain the underlying evidence. Logs `w5-direct-10.log`, `11.log`,
`12.log`, `14.log` and `15.log` record backend regressions, the final real
gate, focused padding checks and output verification. No remote CI was
monitored; W5 does not close the remaining workflow/platform/release gates.

Reproduce the native capture from the candidate root in fresh R with the
preserved historical checkout:

```powershell
& 'C:\Program Files\R\R-4.6.2\bin\x64\Rscript.exe' --vanilla data-raw\generate_native_simulation_contract.R C:\benchmarks\native-oracle C:\benchmarks\native-simulation-contract-new.rds
Get-FileHash tests\testthat\fixtures\native-simulation-contract.rds,C:\benchmarks\native-simulation-contract-new.rds -Algorithm MD5
```

The real test is
`real fitted Julia simulations follow the approved conditional observation contract`
in `test-julia-backend.R`, enabled by `FIMS_RUN_JULIA_INTEGRATION=true`.
The preserved `w5-real-gate.R` driver selects that exact test and captures its
actual outputs and profiles. Running the complete backend file with that flag
also executes the other existing opt-in fitting/diagnostic gates.
