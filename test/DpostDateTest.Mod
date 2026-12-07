MODULE DpostDateTest;
(* Tests of DpostDate. The makefile runs this as ./DpostDateTest with
   TZ=America/St_Johns, a zone whose offset has minutes in it, -03:30 in
   winter and -02:30 in summer, and SOURCE_DATE_EPOCH=86400, a day after
   1970 began.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, DpostDate, S := RoffStrings;

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

(* Epoch reads s as want, or gives the message want *)
PROCEDURE Good(s-: ARRAY OF CHAR; want: HUGEINT; name: ARRAY OF CHAR);
  VAR n: HUGEINT; msg: S.String;
BEGIN
  Report(DpostDate.Epoch(s, n, msg) & (n = want), name)
END Good;

PROCEDURE Bad(s-, want-: ARRAY OF CHAR; name: ARRAY OF CHAR);
  VAR n: HUGEINT; msg: S.String; ok: BOOLEAN;
BEGIN
  ok := ~DpostDate.Epoch(s, n, msg) & S.Equal(msg^, want);
  Report(ok, name);
  IF ~ok & (msg # NIL) THEN Out.String("  got: "); Out.String(msg^); Out.Ln END
END Bad;

(* The date at seconds, local or UTC, as ctime and PDF write it *)
PROCEDURE At(seconds: HUGEINT; utc: BOOLEAN; ctime, pdf, name: ARRAY OF CHAR);
  VAR d: DpostDate.Date; c, p: ARRAY 64 OF CHAR;
BEGIN
  DpostDate.At(d, seconds, utc);
  DpostDate.Ctime(d, c); DpostDate.Pdf(d, p);
  Report(S.Equal(c, ctime) & S.Equal(p, pdf), name);
  IF ~S.Equal(c, ctime) OR ~S.Equal(p, pdf) THEN
    Out.String("  got: "); Out.String(c); Out.String(", "); Out.String(p);
    Out.Ln
  END
END At;

PROCEDURE TestGet;
  VAR d: DpostDate.Date; msg: S.String; c, p: ARRAY 64 OF CHAR; ok: BOOLEAN;
BEGIN
  ok := DpostDate.Get(d, msg);
  DpostDate.Ctime(d, c); DpostDate.Pdf(d, p);
  Report(ok & S.Equal(c, "Fri Jan  2 00:00:00 1970")
    & S.Equal(p, "(D:19700102000000+00'00')"),
    "Get: SOURCE_DATE_EPOCH, in UTC")
END TestGet;

BEGIN
  failures := 0;
  Good("86400", 86400, "Epoch: digits");
  Good("  +42", 42, "Epoch: blanks and a plus");
  Good("-5", -5, "Epoch: a minus");
  Good("-62135510400", -62135510400, "Epoch: the least, 0001-01-02");
  Good("253402128000", 253402128000, "Epoch: the most, 9999-12-30");
  Bad("ab", "no digits found: 'ab'", "Epoch: no digits");
  Bad("", "no digits found: ''", "Epoch: empty");
  Bad("-", "no digits found: '-'", "Epoch: a sign alone");
  Bad("12x3", "trailing garbage: 'x3'", "Epoch: trailing garbage");
  Bad("12 ", "trailing garbage: ' '", "Epoch: a blank after");
  Bad("253402128001", "strtol: Numerical result out of range",
    "Epoch: after 9999-12-30");
  Bad("-62135510401", "strtol: Numerical result out of range",
    "Epoch: before 0001-01-02");
  Bad("99999999999999999999999", "strtol: Numerical result out of range",
    "Epoch: past 64 bits");

  At(0, TRUE, "Thu Jan  1 00:00:00 1970", "(D:19700101000000+00'00')",
    "At: 1970, UTC");
  At(-62135510400, TRUE, "Tue Jan  2 00:00:00 1", "(D:00010102000000+00'00')",
    "At: the year 1, UTC");
  At(253402128000, TRUE, "Thu Dec 30 00:00:00 9999",
    "(D:99991230000000+00'00')", "At: the year 9999, UTC");
  At(1768478400, FALSE, "Thu Jan 15 08:30:00 2026",
    "(D:20260115083000-03'30')", "At: St. John's in winter, -03:30");
  At(1784116800, FALSE, "Wed Jul 15 09:30:00 2026",
    "(D:20260715093000-02'30')", "At: St. John's in summer, -02:30");
  TestGet;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END DpostDateTest.
