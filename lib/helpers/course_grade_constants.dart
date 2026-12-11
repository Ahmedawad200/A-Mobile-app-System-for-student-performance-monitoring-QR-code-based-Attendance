/// Course grade structure: same scale for Current and Predicted (total 100).
///
/// - **Current grade** = part before final: max **40** (no lab) or **50** (with lab).
/// - **Final exam** = max **60** (no lab) or **50** (with lab).
/// - **Total** = **100** (current part + final).
library;

/// Total course points (same for no-lab and with-lab).
const double courseTotalDegrees = 100.0;

/// Max points before final (no lab): midterm 20 + yearwork 10 + attendance 10 = 40.
const double currentPartMaxNoLab = 40.0;

/// Max points for final exam when course has no lab.
const double finalMaxNoLab = 60.0;

/// Max points before final (with lab): midterm 20 + yearwork 10 + attendance 10 + practical 10 = 50.
const double currentPartMaxWithLab = 50.0;

/// Max points for final exam when course has lab.
const double finalMaxWithLab = 50.0;
