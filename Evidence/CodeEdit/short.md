# Adjustable gantry · UNSUPPORTED

IKARUS SPANVYR 0.5 / Studio mechanics 0.3

Revision `68fe07bd5d39a638c2fe02e9360663b2dbd110d785a6df29b4f09d28e55ef936`

Nominal geometry and materials. Linear static bending excludes contact and self-weight. No certification.

| Requirement | Result | Actual | Expected | Tolerance | Unit |
|---|---|---:|---:|---:|---|
| Guide clearance | PASS | 1.5 | ≥ 1 | 0.001 | mm |
| Bench footprint | PASS | 268 | ≤ 410 | 0.01 | mm |
| Worst travel | UNSUPPORTED | — | ≤ 0.52 | 0.001 | mm |
| Worst stress | UNSUPPORTED | — | ≤ 2 | 0.001 | MPa |

The absolute tolerance relaxes each bound in its test direction. Margins include that allowance.

## PASS · Guide clearance

clearance · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) and Front guide (E70A05D0-4EFD-4B58-8721-127000000016)

Axis-aligned boxes · Euclidean gap, positive shared volume always fails. Within tolerance. Margin 0.501 mm

## PASS · Bench footprint

assemblyX · Production assembly · world X

World extent of all production primitives · analytic axis projections. Within tolerance. Margin 142.01 mm

## UNSUPPORTED · Worst travel

caseTravel · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

Euler–Bernoulli 0.3 · worst absolute analytical peak across primary and factored cases. Primary &#183; L&#47;h &#60; 10. Shear deformation may matter. Centre lift &#183; L&#47;h &#60; 10. Shear deformation may matter. Distributed &#183; L&#47;h &#60; 10. Shear deformation may matter.

## UNSUPPORTED · Worst stress

caseStress · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

Euler–Bernoulli 0.3 · worst absolute analytical peak across primary and factored cases. Primary &#183; L&#47;h &#60; 10. Shear deformation may matter. Centre lift &#183; L&#47;h &#60; 10. Shear deformation may matter. Distributed &#183; L&#47;h &#60; 10. Shear deformation may matter.

## Model inputs

| Project parameter | Expression | Value |
|---|---|---:|
| span | 190 | 190 |
| rail&#95;width | 34 | 34 |
| running&#95;gap | 1.5 | 1.5 |
| half | span &#47; 2 | 95 |
| carriage | span &#47; 10 | 19 |
| guide | rail&#95;width &#47; 2 &#43; 3 &#43; running&#95;gap | 21.5 |

| Component | Field | Expression | mm |
|---|---|---|---:|
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) | Length | span | 190 |
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) | Width | rail&#95;width | 34 |
| Left foot (E70A05D0-4EFD-4B58-8721-127000000002) | Local X | -half | -95 |
| Left upright (E70A05D0-4EFD-4B58-8721-127000000003) | Local X | -half | -95 |
| Left saddle (E70A05D0-4EFD-4B58-8721-127000000004) | Local X | -half | -95 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) | Local X | -half &#43; 6 | -89 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) | Width | rail&#95;width | 34 |
| Left back pad (E70A05D0-4EFD-4B58-8721-127000000006) | Local X | -half | -95 |
| Left front pad (E70A05D0-4EFD-4B58-8721-127000000007) | Local X | -half | -95 |
| Right foot (E70A05D0-4EFD-4B58-8721-127000000008) | Local X | half | 95 |
| Right upright (E70A05D0-4EFD-4B58-8721-127000000009) | Local X | half | 95 |
| Right saddle (E70A05D0-4EFD-4B58-8721-127000000010) | Local X | half | 95 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) | Local X | half - 6 | 89 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) | Width | rail&#95;width | 34 |
| Right back pad (E70A05D0-4EFD-4B58-8721-127000000012) | Local X | half | 95 |
| Right front pad (E70A05D0-4EFD-4B58-8721-127000000013) | Local X | half | 95 |
| Base plate (E70A05D0-4EFD-4B58-8721-127000000014) | Length | span &#43; 78 | 268 |
| Sled (E70A05D0-4EFD-4B58-8721-127000000015) | Local X | carriage | 19 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) | Local X | carriage | 19 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) | Local Z | guide | 21.5 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) | Local X | carriage | 19 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) | Local Z | -guide | -21.5 |
| Yoke (E70A05D0-4EFD-4B58-8721-127000000018) | Local X | carriage | 19 |
| Stem (E70A05D0-4EFD-4B58-8721-127000000019) | Local X | carriage | 19 |
| Test mass (E70A05D0-4EFD-4B58-8721-127000000020) | Local X | carriage | 19 |
| Front inlay (E70A05D0-4EFD-4B58-8721-127000000021) | Local X | carriage | 19 |

| Production instance | Origin XYZ (mm) | X range (mm) | Y range (mm) | Z range (mm) |
|---|---|---|---|---|
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) #1 | 0, 142, 0 | -95 to 95 | 132 to 152 | -17 to 17 |
| Left foot (E70A05D0-4EFD-4B58-8721-127000000002) #1 | -95, 7, 0 | -127 to -63 | 0 to 14 | -50 to 50 |
| Left upright (E70A05D0-4EFD-4B58-8721-127000000003) #1 | -95, 70, 0 | -107 to -83 | 14 to 126 | -18 to 18 |
| Left saddle (E70A05D0-4EFD-4B58-8721-127000000004) #1 | -95, 129, 0 | -113 to -77 | 126 to 132 | -24 to 24 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) #1 | -89, 160, 0 | -95 to -83 | 152 to 168 | -17 to 17 |
| Left back pad (E70A05D0-4EFD-4B58-8721-127000000006) #1 | -95, 17, -35 | -112 to -78 | 14 to 20 | -42 to -28 |
| Left front pad (E70A05D0-4EFD-4B58-8721-127000000007) #1 | -95, 17, 35 | -112 to -78 | 14 to 20 | 28 to 42 |
| Right foot (E70A05D0-4EFD-4B58-8721-127000000008) #1 | 95, 7, 0 | 63 to 127 | 0 to 14 | -50 to 50 |
| Right upright (E70A05D0-4EFD-4B58-8721-127000000009) #1 | 95, 70, 0 | 83 to 107 | 14 to 126 | -18 to 18 |
| Right saddle (E70A05D0-4EFD-4B58-8721-127000000010) #1 | 95, 129, 0 | 77 to 113 | 126 to 132 | -24 to 24 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) #1 | 89, 160, 0 | 83 to 95 | 152 to 168 | -17 to 17 |
| Right back pad (E70A05D0-4EFD-4B58-8721-127000000012) #1 | 95, 17, -35 | 78 to 112 | 14 to 20 | -42 to -28 |
| Right front pad (E70A05D0-4EFD-4B58-8721-127000000013) #1 | 95, 17, 35 | 78 to 112 | 14 to 20 | 28 to 42 |
| Base plate (E70A05D0-4EFD-4B58-8721-127000000014) #1 | 0, -5, 0 | -134 to 134 | -10 to 0 | -60 to 60 |
| Sled (E70A05D0-4EFD-4B58-8721-127000000015) #1 | 19, 160, 0 | -5 to 43 | 152 to 168 | -31 to 31 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) #1 | 19, 141, 21.5 | 1 to 37 | 130 to 152 | 18.5 to 24.5 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) #1 | 19, 141, -21.5 | 1 to 37 | 130 to 152 | -24.5 to -18.5 |
| Yoke (E70A05D0-4EFD-4B58-8721-127000000018) #1 | 19, 123, 0 | -5 to 43 | 116 to 130 | -31 to 31 |
| Stem (E70A05D0-4EFD-4B58-8721-127000000019) #1 | 19, 95, 0 | 13 to 25 | 74 to 116 | -6 to 6 |
| Test mass (E70A05D0-4EFD-4B58-8721-127000000020) #1 | 19, 60, 0 | -2 to 40 | 46 to 74 | -21 to 21 |
| Front inlay (E70A05D0-4EFD-4B58-8721-127000000021) #1 | 19, 60, 22 | 5 to 33 | 54 to 66 | 21 to 23 |

### Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

beam · PLA · solid · `length_mm` 190 · `width_mm` 34 · `height_mm` 20 · `density_kg_m3` 1240 · `modulus_gpa` 3 · `force_n` 30

Pin + roller · 30 N at x/L = 0.6 · 0 N/m · 0 N·m

Centre lift · factor 1.25 × [Pin + roller · 40 N at x/L = 0.5 · 0 N/m · 0 N·m]

Distributed · factor 1 × [Pin + roller · 0 N at x/L = 0.5 · 120 N/m · 0 N·m]

Area 680 mm² · I 22666.6666667 mm⁴

### Left foot (E70A05D0-4EFD-4B58-8721-127000000002)

block · Aluminium · `length_mm` 64 · `width_mm` 100 · `height_mm` 14 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Left upright (E70A05D0-4EFD-4B58-8721-127000000003)

block · Aluminium · `length_mm` 24 · `width_mm` 36 · `height_mm` 112 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Left saddle (E70A05D0-4EFD-4B58-8721-127000000004)

block · Aluminium · `length_mm` 36 · `width_mm` 48 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Left stop (E70A05D0-4EFD-4B58-8721-127000000005)

block · Aluminium · `length_mm` 12 · `width_mm` 34 · `height_mm` 16 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Left back pad (E70A05D0-4EFD-4B58-8721-127000000006)

block · Aluminium · `length_mm` 34 · `width_mm` 14 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Left front pad (E70A05D0-4EFD-4B58-8721-127000000007)

block · Aluminium · `length_mm` 34 · `width_mm` 14 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right foot (E70A05D0-4EFD-4B58-8721-127000000008)

block · Aluminium · `length_mm` 64 · `width_mm` 100 · `height_mm` 14 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right upright (E70A05D0-4EFD-4B58-8721-127000000009)

block · Aluminium · `length_mm` 24 · `width_mm` 36 · `height_mm` 112 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right saddle (E70A05D0-4EFD-4B58-8721-127000000010)

block · Aluminium · `length_mm` 36 · `width_mm` 48 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right stop (E70A05D0-4EFD-4B58-8721-127000000011)

block · Aluminium · `length_mm` 12 · `width_mm` 34 · `height_mm` 16 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right back pad (E70A05D0-4EFD-4B58-8721-127000000012)

block · Aluminium · `length_mm` 34 · `width_mm` 14 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Right front pad (E70A05D0-4EFD-4B58-8721-127000000013)

block · Aluminium · `length_mm` 34 · `width_mm` 14 · `height_mm` 6 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Base plate (E70A05D0-4EFD-4B58-8721-127000000014)

plate · Aluminium · `length_mm` 268 · `width_mm` 120 · `height_mm` 10 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Sled (E70A05D0-4EFD-4B58-8721-127000000015)

block · Brass · `length_mm` 48 · `width_mm` 62 · `height_mm` 16 · `density_kg_m3` 8500 · `modulus_gpa` 100

### Front guide (E70A05D0-4EFD-4B58-8721-127000000016)

block · Aluminium · `length_mm` 36 · `width_mm` 6 · `height_mm` 22 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Rear guide (E70A05D0-4EFD-4B58-8721-127000000017)

block · Aluminium · `length_mm` 36 · `width_mm` 6 · `height_mm` 22 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Yoke (E70A05D0-4EFD-4B58-8721-127000000018)

block · Brass · `length_mm` 48 · `width_mm` 62 · `height_mm` 14 · `density_kg_m3` 8500 · `modulus_gpa` 100

### Stem (E70A05D0-4EFD-4B58-8721-127000000019)

block · Aluminium · `length_mm` 12 · `width_mm` 12 · `height_mm` 42 · `density_kg_m3` 2700 · `modulus_gpa` 69

### Test mass (E70A05D0-4EFD-4B58-8721-127000000020)

block · Brass · `length_mm` 42 · `width_mm` 42 · `height_mm` 28 · `density_kg_m3` 8500 · `modulus_gpa` 100

### Front inlay (E70A05D0-4EFD-4B58-8721-127000000021)

block · Aluminium · `length_mm` 28 · `width_mm` 2 · `height_mm` 12 · `density_kg_m3` 2700 · `modulus_gpa` 69
