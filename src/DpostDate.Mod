MODULE DpostDate;
(* DpostDate: the date dpost writes in its header, in %%CreationDate as
   ctime writes it ("Mon Dec  7 16:23:23 2026") and in the pdfmark's
   /CreationDate as PDF has it ("(D:20261207162323-05'00')").

   The C (dpost.c, header and pdfdate) gives the time now, local. Its
   offset from UTC is the zone's standard one, plus an hour in daylight
   saving time, and west of UTC its minutes are written negative, so
   St. John's -03:30 is "-03'-30'"; poroff writes the offset in force,
   "-03'30'". As grops does, poroff gives the time SOURCE_DATE_EPOCH
   names instead, if it is set, in UTC, with the offset "+00'00'"; and,
   as grops does, a value that isn't a number is a fatal error, in
   grops' words (PLAN.md, Phase 6.2, choice 3).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Calendar, Clocks, Instants, TimeZones, RoffArgs, S := RoffStrings;

CONST
  (* the seconds dpost takes from SOURCE_DATE_EPOCH: from 0001-01-02
     to 9999-12-30, so the year has four digits in any zone *)
  MinSeconds = -62135510400;
  MaxSeconds = 253402128000;
  Days = "SunMonTueWedThuFriSat";
  Months = "JanFebMarAprMayJunJulAugSepOctNovDec";

TYPE
  Date* = Calendar.OffsetDateTime;

(* Reads SOURCE_DATE_EPOCH's value s into seconds, as groff reads it
   (strtoll, base 10: blanks, a sign, digits), or gives FALSE and msg,
   groff's message: "no digits found: 's'", "trailing garbage: 'rest'",
   or "strtol: Numerical result out of range" for a time beyond the
   years 1 to 9999, where groff's bound is the long's *)
PROCEDURE Epoch*(s-: ARRAY OF CHAR; VAR seconds: HUGEINT;
    VAR msg: S.String): BOOLEAN;
  VAR i, start: LONGINT; neg, over: BOOLEAN;
BEGIN
  i := 0; seconds := 0; over := FALSE;
  WHILE S.IsSpace(s[i]) DO INC(i) END;
  neg := s[i] = "-";
  IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
  start := i;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO
    IF seconds > MaxSeconds THEN over := TRUE
    ELSE seconds := seconds * 10 + ORD(s[i]) - ORD("0")
    END;
    INC(i)
  END;
  IF neg THEN seconds := -seconds END;
  IF i = start THEN
    msg := S.Concat3("no digits found: '", s, "'"); RETURN FALSE
  ELSIF s[i] # 0X THEN
    msg := S.Sub(s, i, S.Length(s) - i);
    msg := S.Concat3("trailing garbage: '", msg^, "'"); RETURN FALSE
  ELSIF over OR (seconds < MinSeconds) OR (seconds > MaxSeconds) THEN
    msg := S.New("strtol: Numerical result out of range"); RETURN FALSE
  END;
  RETURN TRUE
END Epoch;

(* The date at seconds since 1970 UTC: in UTC if utc, else in the local
   zone (TZ, as the C library has it) *)
PROCEDURE At*(VAR d: Date; seconds: HUGEINT; utc: BOOLEAN);
  VAR t: Instants.Instant;
BEGIN
  Instants.FromUnix(t, seconds, 0);
  IF utc THEN Calendar.FromInstant(d, t, 0)
  ELSE TimeZones.ToLocal(TimeZones.Local(), t, d)
  END
END At;

(* The time now, local, whatever SOURCE_DATE_EPOCH says: for dpost -I,
   which goes on after a bad one *)
PROCEDURE Now*(VAR d: Date);
  VAR t: Instants.Instant;
BEGIN
  Clocks.Now(t);
  TimeZones.ToLocal(TimeZones.Local(), t, d)
END Now;

(* The date to write: SOURCE_DATE_EPOCH's in UTC if it is set, or the
   time now, local; FALSE and msg if SOURCE_DATE_EPOCH is bad *)
PROCEDURE Get*(VAR d: Date; VAR msg: S.String): BOOLEAN;
  VAR e: S.String; seconds: HUGEINT;
BEGIN
  e := RoffArgs.Getenv("SOURCE_DATE_EPOCH");
  IF e # NIL THEN
    IF ~Epoch(e^, seconds, msg) THEN RETURN FALSE END;
    At(d, seconds, TRUE)
  ELSE
    Now(d)
  END;
  RETURN TRUE
END Get;

PROCEDURE Append(VAR s: ARRAY OF CHAR; VAR i: LONGINT; ch: CHAR);
BEGIN
  s[i] := ch; INC(i); s[i] := 0X
END Append;

(* n in width digits, zeros before it, as "%0*d" writes n >= 0 *)
PROCEDURE Digits(VAR s: ARRAY OF CHAR; VAR i: LONGINT; n: LONGINT;
    width: INTEGER);
  VAR d: ARRAY 12 OF CHAR; k: INTEGER;
BEGIN
  k := 0;
  REPEAT d[k] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(k)
  UNTIL n = 0;
  WHILE width > k DO Append(s, i, "0"); DEC(width) END;
  WHILE k > 0 DO DEC(k); Append(s, i, d[k]) END
END Digits;

(* Three letters of names, the nth *)
PROCEDURE Name(VAR s: ARRAY OF CHAR; VAR i: LONGINT; names-: ARRAY OF CHAR;
    n: LONGINT);
BEGIN
  Append(s, i, names[3 * n]); Append(s, i, names[3 * n + 1]);
  Append(s, i, names[3 * n + 2])
END Name;

(* d as ctime writes it, less its newline: "Mon Dec  7 16:23:23 2026" *)
PROCEDURE Ctime*(d: Date; VAR s: ARRAY OF CHAR);
  VAR i: LONGINT; date: Calendar.Date;
BEGIN
  i := 0; s[0] := 0X;
  date.year := d.year; date.month := d.month; date.day := d.day;
  Name(s, i, Days, Calendar.DayOfWeek(date) MOD 7); Append(s, i, " ");
  Name(s, i, Months, d.month - 1); Append(s, i, " ");
  IF d.day < 10 THEN Append(s, i, " ") END;
  Digits(s, i, d.day, 1); Append(s, i, " ");
  Digits(s, i, d.hour, 2); Append(s, i, ":");
  Digits(s, i, d.minute, 2); Append(s, i, ":");
  Digits(s, i, d.second, 2); Append(s, i, " ");
  Digits(s, i, d.year, 1)
END Ctime;

(* d as PDF's date string, in parentheses: "(D:20261207162323-05'00')" *)
PROCEDURE Pdf*(d: Date; VAR s: ARRAY OF CHAR);
  VAR i, off: LONGINT;
BEGIN
  i := 0; s[0] := 0X;
  Append(s, i, "("); Append(s, i, "D"); Append(s, i, ":");
  Digits(s, i, d.year, 4); Digits(s, i, d.month, 2); Digits(s, i, d.day, 2);
  Digits(s, i, d.hour, 2); Digits(s, i, d.minute, 2);
  Digits(s, i, d.second, 2);
  off := d.offset;
  IF off < 0 THEN Append(s, i, "-"); off := -off ELSE Append(s, i, "+") END;
  Digits(s, i, off DIV 3600, 2); Append(s, i, "'");
  Digits(s, i, off DIV 60 MOD 60, 2); Append(s, i, "'"); Append(s, i, ")")
END Pdf;

END DpostDate.
