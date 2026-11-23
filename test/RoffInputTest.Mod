MODULE RoffInputTest;
(* Tests of RoffInput. It writes its own input, input.tmp, in the
   directory it runs in (build/test), reads it back, and removes it:
   200 lines of 50 bytes, more than two buffers' worth (10000 bytes),
   then one of 300 bytes holding a 0X, longer than ReadLine's first
   buffer (128), then "end" with no newline. *)

IMPORT Out, UnixFiles, UnixErrors, RoffInput, S := RoffStrings;

CONST Name = "input.tmp";

VAR failures: INTEGER;

PROCEDURE Report(ok: BOOLEAN; name: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - "); INC(failures) END;
  Out.String(name); Out.Ln
END Report;

(* The byte at place i of line k (from 0) of the 200 *)
PROCEDURE Byte(k, i: LONGINT): CHAR;
BEGIN
  IF i = 49 THEN RETURN 0AX END;
  RETURN CHR(ORD("A") + (k + i) MOD 26)
END Byte;

PROCEDURE WriteInput;
  VAR buf: ARRAY 10400 OF CHAR; n, k, i, fd, done: LONGINT;
    err: UnixErrors.Error; ok: BOOLEAN;
BEGIN
  n := 0;
  FOR k := 0 TO 199 DO
    FOR i := 0 TO 49 DO buf[n] := Byte(k, i); INC(n) END
  END;
  FOR i := 0 TO 298 DO buf[n] := "x"; INC(n) END;
  buf[n - 150] := 0X;
  buf[n] := 0AX; INC(n);
  buf[n] := "e"; buf[n + 1] := "n"; buf[n + 2] := "d"; INC(n, 3);
  ok := UnixFiles.OpenWrite(Name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, n, done, err);
  ASSERT(ok & (done = n));
  UnixFiles.Close(fd)
END WriteInput;

PROCEDURE TestRead;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR;
    n, k, i: LONGINT; same: BOOLEAN;
BEGIN
  IF ~RoffInput.Open(Name, r, err) THEN Report(FALSE, "Open"); RETURN END;
  Report(S.Equal(r.name^, Name), "Open, the name");
  same := TRUE;
  FOR k := 0 TO 199 DO
    FOR i := 0 TO 49 DO
      same := same & RoffInput.Read(r, ch) & (ch = Byte(k, i))
    END
  END;
  Report(same, "Read, across buffers");
  Report(r.line = 200, "line, the newlines read");
  n := 0;
  WHILE RoffInput.Read(r, ch) DO INC(n) END;
  Report((n = 303) & (ch = 0X) & r.eof, "Read to the end");
  Report(~RoffInput.Read(r, ch), "Read after the end");
  Report(r.line = 201, "line at the end");
  RoffInput.Close(r)
END TestRead;

PROCEDURE TestReadLine;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; line: S.String;
    len, k, i, lines: LONGINT; same: BOOLEAN;
BEGIN
  IF ~RoffInput.Open(Name, r, err) THEN Report(FALSE, "Open"); RETURN END;
  line := NIL; same := TRUE; lines := 0;
  FOR k := 0 TO 199 DO
    same := same & RoffInput.ReadLine(r, line, len) & (len = 50);
    FOR i := 0 TO 49 DO same := same & (line[i] = Byte(k, i)) END;
    INC(lines)
  END;
  Report(same & (lines = 200), "ReadLine");
  Report(RoffInput.ReadLine(r, line, len) & (len = 300) & (line[149] = 0X)
    & (line[150] = "x") & (line[299] = 0AX) & (line[300] = 0X),
    "ReadLine, long, with a 0X");
  Report(RoffInput.ReadLine(r, line, len) & (len = 3) & (line[2] = "d")
    & (line[3] = 0X), "ReadLine, no newline at the end");
  Report(~RoffInput.ReadLine(r, line, len) & (len = 0), "ReadLine at the end");
  RoffInput.Close(r)
END TestReadLine;

PROCEDURE TestErrors;
  VAR r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  Report(~RoffInput.Open("no-such-file", r, err) & (r = NIL)
    & (err.code = UnixErrors.ENOENT), "Open, no such file");
  Report(S.Equal(err.text, "no-such-file: No such file or directory"),
    "Open, perror's message");
  r := RoffInput.OpenStdin("<standard input>");
  Report(S.Equal(r.name^, "<standard input>") & ~r.eof, "OpenStdin");
  RoffInput.Close(r)
END TestErrors;

PROCEDURE RemoveInput;
  VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(Name, err) THEN Out.String(err.text); Out.Ln END
END RemoveInput;

BEGIN
  failures := 0;
  WriteInput; TestRead; TestReadLine; TestErrors; RemoveInput;
  IF failures # 0 THEN Out.Int(failures, 0); Out.String(" failed"); Out.Ln END
END RoffInputTest.
