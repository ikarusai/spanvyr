# Adjustable gantry · FAIL

IKARUS SPANVYR 0.5 / Studio mechanics 0.3

Revision `53d360b6e96e07bf361bada32c1f630acbfdd1be0575d704df47f35229ee0c9b`

Nominal geometry and materials. Linear static bending excludes contact and self-weight. No certification.

| Requirement | Result | Actual | Expected | Tolerance | Unit |
|---|---|---:|---:|---:|---|
| Guide clearance | FAIL | 0 | ≥ 1 | 0.001 | mm |
| Bench footprint | PASS | 398 | ≤ 410 | 0.01 | mm |
| Worst travel | PASS | 0.501960784314 | ≤ 0.52 | 0.001 | mm |
| Worst stress | PASS | 1.76470588235 | ≤ 2 | 0.001 | MPa |

The absolute tolerance relaxes each bound in its test direction. Margins include that allowance.

## FAIL · Guide clearance

clearance · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) and Front guide (E70A05D0-4EFD-4B58-8721-127000000016)

Axis-aligned boxes · Euclidean gap, positive shared volume always fails. Shared volume 720.00 mm³. Overlap fails even at a zero gap limit.

## PASS · Bench footprint

assemblyX · Production assembly · world X

World extent of all production primitives · analytic axis projections. Within tolerance. Margin 12.01 mm

## PASS · Worst travel

caseTravel · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

Euler–Bernoulli 0.3 · worst absolute analytical peak across primary and factored cases. Within tolerance. Margin 0.0190392 mm &#183; Centre lift at 160 mm

## PASS · Worst stress

caseStress · Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

Euler–Bernoulli 0.3 · worst absolute analytical peak across primary and factored cases. Within tolerance. Margin 0.236294 MPa &#183; Centre lift at 160 mm

## Model inputs

| Project parameter | Expression | Value |
|---|---|---:|
| span | 320 | 320 |
| rail&#95;width | 34 | 34 |
| running&#95;gap | -1 | -1 |
| half | span &#47; 2 | 160 |
| carriage | span &#47; 10 | 32 |
| guide | rail&#95;width &#47; 2 &#43; 3 &#43; running&#95;gap | 19 |

| Component | Field | Expression | mm |
|---|---|---|---:|
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) | Length | span | 320 |
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) | Width | rail&#95;width | 34 |
| Left foot (E70A05D0-4EFD-4B58-8721-127000000002) | Local X | -half | -160 |
| Left upright (E70A05D0-4EFD-4B58-8721-127000000003) | Local X | -half | -160 |
| Left saddle (E70A05D0-4EFD-4B58-8721-127000000004) | Local X | -half | -160 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) | Local X | -half &#43; 6 | -154 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) | Width | rail&#95;width | 34 |
| Left back pad (E70A05D0-4EFD-4B58-8721-127000000006) | Local X | -half | -160 |
| Left front pad (E70A05D0-4EFD-4B58-8721-127000000007) | Local X | -half | -160 |
| Right foot (E70A05D0-4EFD-4B58-8721-127000000008) | Local X | half | 160 |
| Right upright (E70A05D0-4EFD-4B58-8721-127000000009) | Local X | half | 160 |
| Right saddle (E70A05D0-4EFD-4B58-8721-127000000010) | Local X | half | 160 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) | Local X | half - 6 | 154 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) | Width | rail&#95;width | 34 |
| Right back pad (E70A05D0-4EFD-4B58-8721-127000000012) | Local X | half | 160 |
| Right front pad (E70A05D0-4EFD-4B58-8721-127000000013) | Local X | half | 160 |
| Base plate (E70A05D0-4EFD-4B58-8721-127000000014) | Length | span &#43; 78 | 398 |
| Sled (E70A05D0-4EFD-4B58-8721-127000000015) | Local X | carriage | 32 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) | Local X | carriage | 32 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) | Local Z | guide | 19 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) | Local X | carriage | 32 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) | Local Z | -guide | -19 |
| Yoke (E70A05D0-4EFD-4B58-8721-127000000018) | Local X | carriage | 32 |
| Stem (E70A05D0-4EFD-4B58-8721-127000000019) | Local X | carriage | 32 |
| Test mass (E70A05D0-4EFD-4B58-8721-127000000020) | Local X | carriage | 32 |
| Front inlay (E70A05D0-4EFD-4B58-8721-127000000021) | Local X | carriage | 32 |

| Production instance | Origin XYZ (mm) | X range (mm) | Y range (mm) | Z range (mm) |
|---|---|---|---|---|
| Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001) #1 | 0, 142, 0 | -160 to 160 | 132 to 152 | -17 to 17 |
| Left foot (E70A05D0-4EFD-4B58-8721-127000000002) #1 | -160, 7, 0 | -192 to -128 | 0 to 14 | -50 to 50 |
| Left upright (E70A05D0-4EFD-4B58-8721-127000000003) #1 | -160, 70, 0 | -172 to -148 | 14 to 126 | -18 to 18 |
| Left saddle (E70A05D0-4EFD-4B58-8721-127000000004) #1 | -160, 129, 0 | -178 to -142 | 126 to 132 | -24 to 24 |
| Left stop (E70A05D0-4EFD-4B58-8721-127000000005) #1 | -154, 160, 0 | -160 to -148 | 152 to 168 | -17 to 17 |
| Left back pad (E70A05D0-4EFD-4B58-8721-127000000006) #1 | -160, 17, -35 | -177 to -143 | 14 to 20 | -42 to -28 |
| Left front pad (E70A05D0-4EFD-4B58-8721-127000000007) #1 | -160, 17, 35 | -177 to -143 | 14 to 20 | 28 to 42 |
| Right foot (E70A05D0-4EFD-4B58-8721-127000000008) #1 | 160, 7, 0 | 128 to 192 | 0 to 14 | -50 to 50 |
| Right upright (E70A05D0-4EFD-4B58-8721-127000000009) #1 | 160, 70, 0 | 148 to 172 | 14 to 126 | -18 to 18 |
| Right saddle (E70A05D0-4EFD-4B58-8721-127000000010) #1 | 160, 129, 0 | 142 to 178 | 126 to 132 | -24 to 24 |
| Right stop (E70A05D0-4EFD-4B58-8721-127000000011) #1 | 154, 160, 0 | 148 to 160 | 152 to 168 | -17 to 17 |
| Right back pad (E70A05D0-4EFD-4B58-8721-127000000012) #1 | 160, 17, -35 | 143 to 177 | 14 to 20 | -42 to -28 |
| Right front pad (E70A05D0-4EFD-4B58-8721-127000000013) #1 | 160, 17, 35 | 143 to 177 | 14 to 20 | 28 to 42 |
| Base plate (E70A05D0-4EFD-4B58-8721-127000000014) #1 | 0, -5, 0 | -199 to 199 | -10 to 0 | -60 to 60 |
| Sled (E70A05D0-4EFD-4B58-8721-127000000015) #1 | 32, 160, 0 | 8 to 56 | 152 to 168 | -31 to 31 |
| Front guide (E70A05D0-4EFD-4B58-8721-127000000016) #1 | 32, 141, 19 | 14 to 50 | 130 to 152 | 16 to 22 |
| Rear guide (E70A05D0-4EFD-4B58-8721-127000000017) #1 | 32, 141, -19 | 14 to 50 | 130 to 152 | -22 to -16 |
| Yoke (E70A05D0-4EFD-4B58-8721-127000000018) #1 | 32, 123, 0 | 8 to 56 | 116 to 130 | -31 to 31 |
| Stem (E70A05D0-4EFD-4B58-8721-127000000019) #1 | 32, 95, 0 | 26 to 38 | 74 to 116 | -6 to 6 |
| Test mass (E70A05D0-4EFD-4B58-8721-127000000020) #1 | 32, 60, 0 | 11 to 53 | 46 to 74 | -21 to 21 |
| Front inlay (E70A05D0-4EFD-4B58-8721-127000000021) #1 | 32, 60, 22 | 18 to 46 | 54 to 66 | 21 to 23 |

### Crossbeam (E70A05D0-4EFD-4B58-8721-127000000001)

beam · PLA · solid · `length_mm` 320 · `width_mm` 34 · `height_mm` 20 · `density_kg_m3` 1240 · `modulus_gpa` 3 · `force_n` 30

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

plate · Aluminium · `length_mm` 398 · `width_mm` 120 · `height_mm` 10 · `density_kg_m3` 2700 · `modulus_gpa` 69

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
