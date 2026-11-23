MODULE RoffCtype;
(* RoffCtype: what the C tools learn of a character from glibc's
   C.UTF-8 locale (iswprint, wcwidth), which the reference runs under
   (PLAN.md, "Testing"). col needs both, and nroff's widths will.

   glibc builds its tables from the Unicode data by rules of its own;
   these are those rules, read from what glibc 2.43 answers for every
   value from 0 to 10FFFFH (PLAN.md, Phase 3.2):
   - a code point that is unassigned, a control (Cc), a surrogate, or
     a line or paragraph separator (Zl, Zp) has no width (-1) and is not
     printable; 0 has width 0 and is not printable either;
   - nonspacing and enclosing marks (Mn, Me) and format characters (Cf)
     have width 0, except U+00AD SOFT HYPHEN and the format characters
     that are shown (the prepended concatenation marks, the interlinear
     annotation characters, the Egyptian format controls), which have 1;
   - so do the Hangul medial vowels and final consonants (U+1160..11FF,
     U+D7B0..D7FF), U+200B ZERO WIDTH SPACE and the two Hangul fillers
     (U+3164, U+FFA0);
   - East Asian Wide and Fullwidth characters have width 2, and so do
     the circled numbers on black squares (U+3248..324F), which Unicode
     calls Ambiguous; the rest have 1.
   The data is pounicode's (Unicode 18.0), newer than glibc 2.43's:
   characters assigned since are printable here and not there.

   Values above 10FFFFH, which glibc's decoder makes of 4- to 6-byte
   sequences up to 7FFFFFFFH, are neither.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Unicode;

CONST
  MaxRune = 10FFFFH;

(* wcwidth(r): the columns r takes on a terminal, -1 for one that is not
   printable *)
PROCEDURE Width*(r: INTEGER): INTEGER;
  VAR cat, eaw: INTEGER;
BEGIN
  IF r = 0 THEN RETURN 0 END;
  IF (r < 0) OR (r > MaxRune) THEN RETURN -1 END;
  cat := Unicode.Category(r);
  CASE cat OF
  | Unicode.Cn, Unicode.Cc, Unicode.Cs, Unicode.Zl, Unicode.Zp:
    RETURN -1
  | Unicode.Cf:
    CASE r OF
    | 0ADH, 600H .. 605H, 6DDH, 70FH, 890H .. 891H, 8E2H, 0FFF9H .. 0FFFBH,
      110BDH, 110CDH, 13430H .. 1343FH:
      RETURN 1
    ELSE
      RETURN 0
    END
  | Unicode.Mn, Unicode.Me:
    RETURN 0
  ELSE
    CASE r OF
    | 1160H .. 11FFH, 0D7B0H .. 0D7FFH, 200BH, 3164H, 0FFA0H:
      RETURN 0
    ELSE
      eaw := Unicode.EastAsianWidth(r);
      IF (eaw = Unicode.widthW) OR (eaw = Unicode.widthF)
          OR (r >= 3248H) & (r <= 324FH) THEN
        RETURN 2
      END;
      RETURN 1
    END
  END
END Width;

(* iswprint(r) *)
PROCEDURE IsPrint*(r: INTEGER): BOOLEAN;
BEGIN
  RETURN (r # 0) & (Width(r) >= 0)
END IsPrint;

END RoffCtype.
