# Smart Category Logic Design

## Objective
Harmonize AI/OCR scanned categories with user-defined categories to prevent duplicates (e.g., "Dietary Supplement" vs "Supplement") while retaining specific accuracy (e.g., "Vitamin C" -> "Vitamins").

## The Logic System

### 1. Input Sanitization (The Guard)
**Goal:** Prevent standard variations from entering the system as new categories.
**Mechanism:** Before processing any medication data, run a sanitizer:
- **IF** Category contains `supplement` **AND NOT** `vitamin`:
  - **THEN** Force map to → **"Supplement"**
- **IF** Category contains `vitamin`:
  - **THEN** Force map to → **"Vitamins"**

**Benefit:** "Dietary Supplement", "Food Supplement", "Herbal Supplement" all become **"Supplement"** instantly.

### 2. Priority Mapping (The Brain)
**Goal:** Distinguish between specific types (Vitamins) and general types (Supplements).
**Mechanism:** 2-Tier Priority Check:
- **Priority 1 (High Specificity):** Check for **Vitamins/Minerals** first.
  - Matches: `vitamin`, `multivitamin`, `calcium`, `iron`, `zinc`, etc.
  - Action: Assign to **"Vitamins"**.
  - *Stops processing if matched.*
- **Priority 2 (General):** Check for **Supplements** only if Priority 1 failed.
  - Matches: `protein`, `probiotic`, `fish oil`, `dietary supplement`.
  - Action: Assign to **"Supplement"**.

**benefit:** "Vitamin Supplement" correctly goes to **"Vitamins"** (Priority 1 wins), preventing it from falling into the general "Supplement" bucket.

### 3. Missing Category Resurrection
**Goal:** Ensure the target category exists.
**Mechanism:**
- If mapped to "Supplement" but the category is missing from the list (e.g., deleted by user or app error), **re-create "Supplement"** automatically.
- Prevents the fallback logic from creating a new category with the scanned name (e.g., "Dietary Supplement").

### 4. Fuzzy Badge Matching (The UI)
**Goal:** Show the "Suggested" badge even if names don't match exactly.
**Mechanism:**
- **IF** Scanned = "Dietary Supplement" **AND** Category = "Supplement":
- **THEN** Show **"Suggested"** badge.

## Implementation Status
This logic is fully implemented in `lib/Medication/medicationManagement/addCategory.dart`.
- **Sanitization:** Applied at screen load (`initState`/`_handleSuggestedCategory`).
- **Priority Mapping:** Applied during auto-selection logic.
- **Resurrection:** Applied in fallback logic.
- **Fuzzy Badging:** Applied in list rendering.

## How to Test
1. **Scan "Vitamin C"** -> Result: **"Vitamins"** (Priority 1)
2. **Scan "Vitamin Supplement"** -> Result: **"Vitamins"** (Priority 1 wins over 'supplement' keyword)
3. **Scan "Dietary Supplement"** -> Result: **"Supplement"** (Sanitization/Priority 2)
4. **Scan "Probiotic"** -> Result: **"Supplement"** (Priority 2)
