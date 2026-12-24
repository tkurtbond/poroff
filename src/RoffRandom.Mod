MODULE RoffRandom;
(* RoffRandom: glibc's random(), seeded with 1, which pic's rand() and
   grap's read (neither C seeds it), so their numbers are the same on
   every host, as glibc's on Fedora.

   Written for poroff from glibc's description of random_r.c's TYPE_3
   generator; moved here from PicMath in Phase 12.1, chunk 2.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

CONST
  RandMax* = 2147483647;  (* glibc's RAND_MAX *)

VAR
  r: ARRAY 31 OF HUGEINT;  (* the state, int32_t's *)
  rf, rr: INTEGER;  (* its front and rear, as glibc's fptr and rptr *)

(* random(): TYPE_3, its additive feedback generator, r[i] = r[i-3] +
   r[i-31], its first 310 numbers thrown away, each number the sum
   less its lowest bit *)
PROCEDURE Random*(): INTEGER;
VAR v: HUGEINT;
BEGIN
  v := (r[rf] + r[rr]) MOD 100000000H;  (* as uint32_t *)
  IF v >= 80000000H THEN r[rf] := v - 100000000H ELSE r[rf] := v END;
  rf := (rf + 1) MOD 31; rr := (rr + 1) MOD 31;
  RETURN SHORT(v DIV 2)
END Random;

PROCEDURE Seed;
VAR i, n: INTEGER; word, hi, lo: HUGEINT;
BEGIN
  r[0] := 1; word := 1;
  FOR i := 1 TO 30 DO
    (* 16807 * word % 2147483647, by Schrage's method as glibc does *)
    hi := word DIV 127773; lo := word MOD 127773;
    word := 16807 * lo - 2836 * hi;
    IF word < 0 THEN word := word + 2147483647 END;
    r[i] := word
  END;
  rf := 3; rr := 0;
  FOR i := 1 TO 310 DO n := Random() END
END Seed;

BEGIN
  Seed
END RoffRandom.
