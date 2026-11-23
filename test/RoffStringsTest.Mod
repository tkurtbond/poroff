MODULE RoffStringsTest;
(* Tests of RoffStrings. The results expected of Atoi and Basename are
   glibc's atoi and POSIX basename's on atla (Fedora 44, x86-64),
   2026-11-23. *)

IMPORT Out, S := RoffStrings;

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

PROCEDURE Atoi(s: ARRAY OF CHAR; want: INTEGER);
  VAR got: INTEGER;
BEGIN
  got := S.Atoi(s, 0);
  IF got = want THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String("Atoi of ["); Out.String(s); Out.String("]");
  IF got # want THEN
    Out.String(": "); Out.Int(got, 0); Out.String(", not "); Out.Int(want, 0)
  END;
  Out.Ln
END Atoi;

PROCEDURE Basename(path, want: ARRAY OF CHAR);
  VAR got: S.String;
BEGIN
  got := S.Basename(path);
  IF S.Equal(got^, want) THEN Out.String("ok   - ")
  ELSE Out.String("FAIL - "); INC(failures)
  END;
  Out.String("Basename of ["); Out.String(path); Out.String("]");
  IF ~S.Equal(got^, want) THEN
    Out.String(": ["); Out.String(got^); Out.String("], not [");
    Out.String(want); Out.String("]")
  END;
  Out.Ln
END Basename;

PROCEDURE TestAtoi;
  VAR ws: ARRAY 9 OF CHAR;
BEGIN
  Atoi("0", 0); Atoi("42", 42); Atoi("-42", -42); Atoi("+7", 7);
  (* all six of the C locale's white space, then a number *)
  ws[0] := " "; ws[1] := 09X; ws[2] := 0AX; ws[3] := 0BX; ws[4] := 0CX;
  ws[5] := 0DX; ws[6] := "1"; ws[7] := "2"; ws[8] := 0X;
  Report(S.Atoi(ws, 0) = 12, "Atoi after white space");
  Atoi("12abc", 12); Atoi("abc", 0); Atoi("", 0); Atoi("-", 0);
  Atoi("+", 0); Atoi("- 3", 0); Atoi("00012", 12); Atoi("--1", 0);
  Atoi("0x10", 0);
  (* beyond an int: cut to 32 bits *)
  Atoi("2147483647", 2147483647); Atoi("2147483648", -2147483647 - 1);
  Atoi("-2147483648", -2147483647 - 1); Atoi("-2147483649", 2147483647);
  Atoi("4294967297", 1);
  (* beyond a long: held at LONG_MAX or LONG_MIN, then cut *)
  Atoi("9223372036854775807", -1); Atoi("9223372036854775808", -1);
  Atoi("-9223372036854775808", 0); Atoi("-9223372036854775809", 0);
  Atoi("99999999999999999999", -1); Atoi("-99999999999999999999", 0);
  (* from a place in a string, as for "-s12" *)
  Report(S.Atoi("-s12", 2) = 12, "Atoi from an index");
  Report(S.Atoi("-s", 2) = 0, "Atoi from the end")
END TestAtoi;

PROCEDURE TestBasename;
BEGIN
  Basename("", "."); Basename("/", "/"); Basename("///", "/");
  Basename("a", "a"); Basename("a/", "a"); Basename("/a", "a");
  Basename("/a/b", "b"); Basename("/a/b//", "b"); Basename("a/b/c", "c");
  Basename("./x", "x"); Basename("..", ".."); Basename("/usr/lib/", "lib")
END TestBasename;

PROCEDURE TestStrings;
  VAR s, t: S.String; a: ARRAY 8 OF CHAR;
BEGIN
  s := S.New("abc");
  Report((LEN(s^) = 4) & (s[3] = 0X) & S.Equal(s^, "abc"), "New");
  a := "ab"; Report(S.Length(a) = 2, "Length to the 0X");
  a := "abcdefg"; a[7] := "h";  (* no 0X at all *)
  Report(S.Length(a) = 8, "Length of a full array");
  t := S.Sub("abcdef", 2, 3); Report(S.Equal(t^, "cde"), "Sub");
  t := S.Sub("abc", 2, 10); Report(S.Equal(t^, "c"), "Sub past the end");
  t := S.Sub("abc", 5, 1); Report(S.Equal(t^, ""), "Sub after the end");
  t := S.Concat("ab", "cd"); Report(S.Equal(t^, "abcd"), "Concat");
  t := S.Concat3("/lib", "/", "tmac");
  Report(S.Equal(t^, "/lib/tmac"), "Concat3");
  Report(~S.Equal("ab", "abc") & ~S.Equal("abc", "abd"), "Equal differs");
  Report(S.IsSpace(0BX) & ~S.IsSpace(0EX) & ~S.IsSpace(0A0X), "IsSpace")
END TestStrings;

BEGIN
  failures := 0;
  TestAtoi; TestBasename; TestStrings;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffStringsTest.
