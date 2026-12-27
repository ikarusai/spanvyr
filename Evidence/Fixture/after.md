# Beam fixture · PASS

IKARUS SPANVYR 0.5 / Studio mechanics 0.3

Revision `e8e73b9fd2b134fe118c953450ba89f056ba433f1e649b5acd06ad76101d8173`

Nominal geometry and materials. Linear static bending excludes contact and self-weight. No certification.

| Requirement | Result | Actual | Expected | Tolerance | Unit |
|---|---|---:|---:|---:|---|
| Tip travel | PASS | 0.984165885773 | ≤ 1 | 0.001 | mm |
| Beam mass | PASS | 43.3008 | ≤ 50 | 0.01 | g |
| Span envelope | PASS | 240 | ≤ 240 | 0.01 | mm |
| Width envelope | PASS | 38 | ≤ 38 | 0.01 | mm |
| Height envelope | PASS | 24 | ≤ 24 | 0.01 | mm |

The absolute tolerance relaxes each bound in its test direction. Margins include that allowance.

## PASS · Tip travel

deflection · Test beam (45712110-C197-4AC0-8041-000000000001)

Euler–Bernoulli 0.3 · absolute peak, uniform section, prescribed loads. Within tolerance. Margin 0.0168341 mm

## PASS · Beam mass

mass · Test beam (45712110-C197-4AC0-8041-000000000001)

Analytic volume × nominal density · one instance. Within tolerance. Margin 6.7092 g

## PASS · Span envelope

length · Test beam (45712110-C197-4AC0-8041-000000000001)

Local primitive envelope · X length, Y height, Z width. Within tolerance. Margin 0.01 mm

## PASS · Width envelope

width · Test beam (45712110-C197-4AC0-8041-000000000001)

Local primitive envelope · X length, Y height, Z width. Within tolerance. Margin 0.01 mm

## PASS · Height envelope

height · Test beam (45712110-C197-4AC0-8041-000000000001)

Local primitive envelope · X length, Y height, Z width. Within tolerance. Margin 0.01 mm

## Model inputs

### Test beam (45712110-C197-4AC0-8041-000000000001)

beam · PLA · iBeam · `length_mm` 240 · `width_mm` 38 · `height_mm` 24 · `wall_mm` 1.5 · `density_kg_m3` 1240 · `modulus_gpa` 3 · `force_n` 10

Fixed end · 10 N at x/L = 1 · 0 N/m · 0 N·m

Area 145.5 mm² · I 15607.125 mm⁴ · peak travel |P|L³ / (3EI)
