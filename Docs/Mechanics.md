# Models and independent checks

IKARUS SPANVYR is an educational design tool. All example loads and all reference cases are analytical or simulated. The fixture is a concept assembly. It has no measured response attached. Model limits and user stress thresholds do not certify a design or validate a physical rig.

## Coordinates and units

The persisted model uses m, kg, N, Pa, N·m, N/m and radians. A beam’s local X goes from its support to its far end, Y points up and Z is across the width. Its model origin is at the geometric centre. The analysis coordinate x runs from zero to L. Study views isolate the selected primary member and use its local axes, regardless of placement. A visible hanger has no implicit force. Gravity and contact are excluded.

For a rectangular b by h section, area A = bh and I about Z is bh³/12. The hollow box subtracts an inner (b−2t) by (h−2t) rectangle. The I-section subtracts the two voids whose combined width is b−t and depth h−2t. Equal webs and flanges have thickness t. Both voids have the outside rectangle’s vertical centroid. Mass = ρAL. Surface area includes ends and interior walls. Material presets are round, illustrative model inputs chosen for sensitivity studies. They are not measured stock properties or grade-specific allowables. The original 3 GPa and 2.50 GPa coupons are carried forward as examples. A printed part can be anisotropic and depends on process and build orientation. Poisson ratio is stored for documentation. It does not enter either slender-member model.

## Analytical beam

This is a prismatic, homogeneous, isotropic, small-deflection Euler–Bernoulli beam. Plane cross sections stay normal to the deformed neutral axis. It neglects shear flexibility. Torsion, plasticity, stability, stress concentrations, varying cross sections and out-of-plane loads are excluded. See the [University of Alberta beam notes](https://engcourses-uofa.ca/books/introduction-to-solid-mechanics/plane-beam-approximations/euler-bernoulli-beam/) for the theory.

P acts at a and q over the full span, both positive downward. C is a clockwise end couple. Deflection w is positive down. Upward support reactions are positive. A positive internal bending moment puts the top fibre in tension. This sign differs from the usual positive-sagging convention.

* For a cantilever, R₀ = P+qL, R₁ = 0 and M₀ = Pa+qL²/2+C. The slope at zero is zero.
* For a left pin and right roller, R₁ = (Pa+qL²/2+C)/L and R₀ = P+qL−R₁. M₀ = 0. For bₐ = L−a, the initial slope is [P bₐ a (L+bₐ)/(6L) + qL³/24 − CL/6]/(EI), enforcing w(L) = 0. A negative reaction means hold-down would be required. Physical contact loss is not solved.
* Write ⟨r⟩ = max(r,0). Then M = M₀ − R₀x + P⟨x−a⟩ + qx²/2. V = −dM/dx, and EI w″ = M. At an interior point load, the plotted shear includes both sides. The numeric probe reports the right limit. At span endpoints use the interior limit.
* EI w = EI θ₀ x + M₀x²/2 − R₀x³/6 + P⟨x−a⟩³/6 + qx⁴/24. Top-fibre stress σ = Mh/(2I) and strain ε = σ/E. The 3D bending field varies with actual section height. The diagram reports the top fibre.
* The equations above describe the result. The implementation evaluates equivalent factored contributions separately on either side of a, using the distance to the nearest relevant support. For instance, the cantilever point contribution is P u² (3v−u)/(6EI) with u = min(x,a), v = max(x,a). This avoids subtracting nearly equal full-span values when a is close to zero. A force exactly on a support still appears in its reaction.
* Endpoints, the point load and shear zeros bound the bending moment extrema. Piecewise roots of M partition the slope into monotone intervals, allowing bracketing of all stationary displacements. Plots are sampled separately.

The warnings for L/h below 10, displacement over 5% of span and absolute strain over 0.2% are deliberately simple teaching screens. They are neither universal failure limits nor a safety factor. The nominal stress threshold is user-editable. The field maps are display interpolations. Display deformation rotates drawn sections and scales displacement independently of the numeric solution. The animated fraction changes geometry only. Force symbols follow the projected local vector. For an end-on force, a cross means into the screen and a dot means towards the viewer. A positive beam couple turns clockwise from the front and counterclockwise from the back. The signed label remains visible when the arc is edge-on. The surface adds a cross section at an interior force. Incoming and outgoing triangles use separate shear values there. The rest of each colour field is interpolated between stations. Very close stations may overlap at screen resolution. Read the diagram or study CSV for the numerical limits.

## Independent beam loads

The primary load and each named load are separate Euler–Bernoulli problems on the same uniform section. A positive factor multiplies the signed point force, distributed force and end couple within a case. It leaves the supports and the load location fixed. The plot shades the pointwise minimum and maximum of signed values. Each upper or lower edge may therefore follow different cases at different stations. Reactions belong to their own cases. For every quantity, the governing value is the largest absolute analytical peak across cases. The plotted samples do not determine that peak. The worst-travel and worst-stress requirements require at least one additional named case and reject solver warnings as unsupported.

For the adjustable gantry, `I = 34 × 20³ / 12 = 22,666.6667 mm⁴` and `E = 3,000 N/mm²`. A 40 N midpoint load multiplied by 1.25 produces two 25 N reactions on a 320 mm simple span. The midpoint deflection `PL³/(48EI)` is 0.5019607843 mm. The extreme-fibre stress `(PL/4)(h/2)/I` is 1.764705882 MPa. The separate 120 N/m case uses `5qL⁴/(384EI)` with `q = 0.12 N/mm`. The [Python checks](../Tests/workbench.py) compare these formulas on both spans. The visible hardware contributes modeled mass but supplies no applied load or stiffness to the analytical beam.

## Static fit and design ranking

Inspection uses placed, undeformed production instances, including hidden and patterned copies. Boolean tools are excluded. For aligned boxes, intersect the three coordinate intervals and multiply positive intersection lengths to get common volume. The separation is the norm of nonnegative axis gaps. Section detail chooses the shortest signed translation of the second box to contact on one world axis. A fully contained box can require a larger shift than the intersection width. Other parts may still obstruct that move. Sphere pairs use centre separation with the sphere-intersection volume, including containment. The native roundoff band is 10⁻¹⁰ mm.

Disjoint analytic bounds can prove adequate separation for other primitives. Overlapping bounds alone say nothing about solid penetration. Remaining supported pairs use optional OCCT common volume and distance with kernel modeling tolerances. Truss centreline models and unresolved pairs stay unsupported. Each inspection permits 25,000 pairs, of which at most 512 may go to the kernel. Common volume fails even at a zero minimum gap. Contact passes at zero clearance. A positive assembly-wide minimum can reject intended contacts. Use two selected sources when only their gap matters.

The design study enumerates saved input sets or an inclusive grid of 2–41 points along one literal. Each candidate must meet the project requirements and any requested fit check. The objective is the sum of production instance masses, with the source of the mass calculation recorded. Invalid rows remain visible. Equal masses retain the first passing row. A sample ranking provides no conclusion about unsampled inputs, dimensional variation, moving clearances or physical qualification.

## Beam elements

The optional comparison uses an independent finite-element formulation for the same 1D bending problem. It is not a general solid solver. Each two-node element has cubic Hermite displacement interpolation and four degrees of freedom, w and dw/dx at each end. The stiffness integrates EI times the product of second shape-function derivatives. See [TU Delft’s Euler–Bernoulli element derivation](https://teachbooks.tudelft.nl/computational-modelling/structural_linear/euler_bernouilli.html).

The uniform-load vector is q times [h/2, h²/12, h/2, −h²/12] for element length h. The point load is distributed with Hermite shape functions at the load. C is applied to the end rotation. Constrained rows and columns are eliminated. Curvature recovers signed bending stress and strain. The FE view reports absolute differences against the continuous beam, sampled at eighth-element spacing, endpoints, the point load and the analytical displacement peak. The convergence study is a numerical cross-check, not experimental evidence.

For the 240 × 30 × 16 mm solid, E = 3 GPa, q = 180 N/m, the uniform-load solution is quartic. The difference from its cubic interpolant at distance s into an element is q s²(h−s)²/(24EI). This expression vanishes with its first derivative at both ends and has the required leading coefficient. The midpoint displacement error is qh⁴/(384EI). The absolute stress error at either end is qh²c/(12I), with c = 8 mm from the neutral axis. Tests check these magnitudes for both support cases and the expected 16× and 4× improvements when h halves. A tip point force on a uniform cantilever has a cubic displacement polynomial, so even one element can reproduce the response up to roundoff. Mixed load, off-node force, zero load, end moment, both supports and meshes up to 64 elements are checked too. At an interior node, the default trace uses the following element. A left-limit request uses the preceding one. A four-ulp test on the dimensionless index prevents roundoff from inadvertently reading the same side twice.

For a second check, the [native demo](../Evidence/Convergence.png) keeps the rig’s I-section. Summing each flange’s centroidal and parallel-axis terms and the web’s centroidal term gives I = 2(38 × 4³ / 12 + 152 × 10²) + 4 × 16³ / 12 = 96,512 / 3 mm⁴. In the equations above use q = 0.18 N/mm, E = 3,000 N/mm², c = 12 mm and h = 240 / n mm. At n = 2 the errors are 243 / 241,280 mm and 243 / 3,016 MPa. Each doubling of n divides them by 16 and 4 respectively until floating-point error becomes significant. These are discrepancies between two calculations. Neither supplies an uncertainty interval for a real beam.

## Planar trusses

Joints translate in two local directions. A pin restrains both. A roller restrains its named degree of freedom. Applied nodal X and Y forces follow the coordinate axes, with Y positive up. Bars carry axial load only with common area πr², stiffness EA/L and tension positive. Each member contributes (EA/L) vvᵀ where v = [−cosθ,−sinθ,cosθ,sinθ]. Axial extension is vᵀu. See [Duke’s matrix stiffness method for trusses](https://people.duke.edu/~hpgavin/cee421/truss-method.pdf).

The solver eliminates restrained degrees of freedom, equilibrates the diagonal and rejects singular or very poorly conditioned Cholesky pivots. It checks the free residual and reconstructs reactions from member equilibrium. It never adds an artificial spring. Joint locations and member stresses have separate readouts. Displacement colour on each displayed bar is the mean of its two endpoint magnitudes. The displacement chart reports each node. Volume and mass are centreline member sums. Joint hardware, overlaps at connections, member bending, buckling, out-of-plane instability and unintended connections at graphical crossings are excluded.

## Numerical oracles

| Reference | Independent expectation |
|---|---|
| 100 mm span, 20 × 11 mm, E = 2.50 GPa, P = 10 N | I = 6,655/3 mm⁴, w(L) = 0.6010518407 mm, root outer-fibre magnitude = 2.479338843 MPa |
| Same coupon | 20 N doubles tip deflection. Double depth at 10 N divides it by 8. Zero loading gives zero stress and motion. |
| Earlier 240 × 30 × 16 mm PLA beam, P = 10 N | 1.5 mm, 1.875 MPa, 625 µε, 142.848 g |
| Simply supported central force | w(L/2) = PL³/(48EI), maximum moment magnitude PL/4 |
| Simply supported full uniform load | w(L/2) = 5qL⁴/(384EI) |
| Pin (−0.1,0), roller (0.1,0), top (0,0.1) in m, P = 100 N downward | Reactions 50 N each. Tie +50 N, diagonals −100/√2 N. Unit-load work gives downward apex motion 10(√2+½)/(EA) metres with EA in N. |

[The independent beam check](../Tests/independent.py) uses rational arithmetic and disjoint, positive section rectangles. At each station a virtual unit force and a virtual unit couple recover displacement and rotation separately. The check integrates M times each virtual moment over EI. On each interval between load and observation points the product is at most cubic, so the 3/8 rule is exact with rational inputs. Twelve quantities at 2,592 stations give 31,104 comparisons. The grid includes both support types, all three profiles, signed loads, a point very close to the clamp and a 1 MN force directly on a support combined with a 10⁻⁹ N/m line load. For nonzero reference deflection and slope the check requires a relative match, with no absolute tolerance that could count a rounded zero as correct.

[The independent Warren check](../Tests/bridge.py) starts from 13 joint coordinates in integer millimetres and 23 bars, with 2.5 mm radius, E = 69 GPa and 120 N down on the central bottom joint. It solves the two force equations per joint with exact fractions, taking each force divided by its bar length as the unknown. It then applies unit loads for all 26 displacement components and sums virtual axial force times actual extension. The expected upward reactions are 60 N each. The bottom centre moves down 0.0738893309 mm. Axial forces run from −186.2068966 to +155.1724138 N. The check compares geometry, supports, connectivity and 327 numeric values against the exported study.

## Energy and efficiency

The built-in energy tool compares stored energy with work during a linear proportional ramp of the loads. For the beam, U = ∫ M²/(2EI) dx and W = [P w(a) + q ∫ w dx + C θ(L)]/2. The code splits at a and uses three-point Gauss–Legendre integration on each smooth interval. The integrands are at most degree four. See [MIT’s beam energy notes](https://live.ocw.mit.edu/courses/16-21-techniques-for-structural-analysis-and-design-spring-2005/26b331e8d4258d9cd36e0686139784be_unit7_beamenergy.pdf) and [NIST’s quadrature reference](https://dlmf.nist.gov/3.5). For the truss U = Σ Nᵢ ΔLᵢ/2 and W = Σ Fⱼ · uⱼ/2. Agreement tests internal consistency only.

The local point stiffness k is the inverse deflection under a unit point load at its own station, holding the other loads fixed. Compliance is a³/(3EI) for a cantilever and a²(L−a)²/(3EIL) for the pin and roller. At a restrained station stiffness is undefined in the interface. The force estimate at the assumed outer-fibre stress threshold applies only to a single point load with a nonzero moment arm. It excludes combined loading and all other failure modes. The two weight-normalized metrics divide k or this force by mass times 9.80665 m/s². Their respective units are m⁻¹ and dimensionless.

## Grid search and challenges

Search holds span, supports and loading fixed. A material list adds a separate grid for each selected material. With no list it uses the current beam material. It enumerates the chosen widths, heights, wall thicknesses and profiles. A solid uses one wall-independent case. Each axis has up to 100 steps including the starting value. The overall cap is 15,000 candidates. Invalid section geometry is counted separately. A feasible candidate satisfies mass, displacement, stress and any minimum stiffness, the material stress screen, L/h ≥ 10, motion ≤ 5% of span and absolute strain ≤ 0.2%. Feasibility assumes ideal restraints, including any required hold-down. The Pareto curve minimizes mass and maximum absolute displacement. Ties within the same rounded 10⁻¹² kg mass bin prefer smaller displacement, then grid order. A discrete winner makes no global claim outside that grid. Sensitivities approximate Δ log(output) / Δ log(input) from independent ±1% perturbations. Invalid or undefined perturbations are omitted.

| Challenge | Fixed span, tip force, E | Limits on motion, stress, mass | Feasible / grid | Least mass and I-section width × height × wall |
|---|---|---|---|---|
| Light span | 240 mm, 10 N, 3 GPa | 1 mm, 12 MPa, 90 g | 232 / 2,925 | 43.3008 g at 38 × 24 × 1.5 mm |
| Loaded arm | 180 mm, 32 N, 2.5 GPa | 2.5 mm, 5 MPa, 70 g | 79 / 1,755 | 41.9616 g at 40 × 18 × 2 mm |

Both use a fixed end, 1,240 kg/m³, b = 12…40 mm in 2 mm steps, h = 10…L/10 mm in 1 mm steps and t = 1.5…4 mm in 0.5 mm steps. The [separate grid calculation](../Tests/challenges.py) uses N and mm. The score for an eligible, feasible design is 100 times minimum grid mass divided by candidate mass, capped at 100. An out-of-grid or failing design scores zero.

## Notebook conventions

The displacement station is a fraction of the captured span. Down is positive. Calibrated displacement = (raw dial − gauge zero) × gain. The symmetric absolute bound is entered in calibrated units. A trial is within that bound if the absolute difference from the model is no larger than the bound, allowing floating-point roundoff. A zero bound requires equality. This comparison excludes model uncertainty and carries no statistical confidence interpretation.

Residual = calibrated displacement − prediction. Absolute percentage discrepancy = 100 × |residual / prediction|, undefined at zero prediction. Saved trials retain their own input snapshot. The four simulated points scale the prescribed load case to 25%, 50%, 75% and 100% at the original peak-motion station and add fixed offsets of −0.018, +0.009, −0.005 and +0.025 mm respectively. Their illustrative bound is ±0.010 mm. No observations from a physical rig or students are included.
