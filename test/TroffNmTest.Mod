MODULE TroffNmTest;
(* Tests of troff's line numbers, margin character and .output:
   TroffFill's .nm, .nn and .mc, TroffLine's donum, and TroffOut's
   .output. .nm with a number, relative and negative ones, with its
   step, separation and indent, one not a number, and alone; .nn with a
   count and with none; numbers in no-fill text, at another size, past
   three digits, and in another environment; .mc with and without a
   distance, a negative one and one not a number, alone, while a line
   is being filled, in no-fill text, with an indent and with .ce; and
   .output with text, with a leading quote, in copy mode, and with
   nothing.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's.

   The documents begin with .nh where they fill, and their words avoid
   the ligatures (fi, fl, ff), which are Phase 7.7's. "%22" is a double
   quote:
     n.tr:
     .do xflag 3
     .nh
     .ll 3i
     .nm 1
     one
     .br
     two
     .br
     .tm ln=\n(ln
     .nm +5 2 1 2
     Here is a long paragraph of words that runs on to several lines, so
     that some are numbered and some are not, as the step of two has it.
     .br
     .tm ln=\n(ln
     .nn 2
     skip
     .br
     skipped too
     .br
     numbered again
     .br
     .nn x
     .tm ln=\n(ln
     again
     .br
     .nm
     stopped
     .br
     .tm ln=\n(ln
     .ps 14
     .nm 98
     .ps 10
     big numbers
     .br
     .nf
     no adjust
     lines
     .fi
     .nm -5 0 -1 -2
     zero
     .br
     .tm ln=\n(ln
     .nm (0-5)
     .tm ln=\n(ln
     neg
     .br
     .nm 7 x
     step x
     .br
     .nm 1000
     past three
     .br
     .nm
     .ev 1
     .nm 1
     in env one
     .br
     .ev
     in env zero
     .br

     m.tr:
     .do xflag 3
     .nh
     .ll 3i
     .mc |
     Here is a long paragraph of words that runs on to several lines, so
     that each has its margin character.
     .br
     .mc * 0.5i
     star at half
     .br
     .mc + -1i
     plus at zero
     .br
     .mc
     none
     .br
     .mc #
     partial line
     .mc
     after removal
     .br
     next line
     .br
     .mc =
     .nf
     no adjust
     .fi
     .mc = x
     nonumb
     .br
     .in 1i
     indented
     .br
     .ce
     centred
     .mc
     .br

     o.tr:
     .do xflag 3
     .output hello world
     text
     .output "  quoted, \n(.l
     .output
     .output \fBbold\fP
     .output "
     .tm done

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph, G := TroffGlyphs;

CONST
  Scenarios = 3;
  Max = 8192;  (* a document's bytes *)
  FontDir = "../lib/poroff/doctools/font";  (* from build/test *)

VAR
  buf: ARRAY Max OF CHAR;  (* the document being made *)
  len: INTEGER;

PROCEDURE Begin;
BEGIN
  len := 0
END Begin;

(* Adds a line to the document: %XX a byte *)
PROCEDURE Add(s: ARRAY OF CHAR);
VAR k: INTEGER;

  PROCEDURE Hex(c: CHAR): INTEGER;
  BEGIN
    IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
    RETURN ORD(c) - ORD("A") + 10
  END Hex;

BEGIN
  k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "%" THEN
      buf[len] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2);
      INC(len)
    ELSE buf[len] := s[k]; INC(len)
    END;
    INC(k)
  END;
  buf[len] := 0AX; INC(len)
END Add;

(* Adds s with no newline after it *)
PROCEDURE Add0(s: ARRAY OF CHAR);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE s[k] # 0X DO buf[len] := s[k]; INC(len); INC(k) END
END Add0;

PROCEDURE Save(name: ARRAY OF CHAR);
VAR fd, done: LONGINT; err: UnixErrors.Error; ok: BOOLEAN;
BEGIN
  ok := UnixFiles.OpenWrite(name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, len, done, err);
  ASSERT(ok & (done = len));
  UnixFiles.Close(fd)
END Save;

PROCEDURE Remove(name: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(name, err) THEN
    RoffOut.String(err.text); RoffOut.Ln
  END
END Remove;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("n.tr", s)
  | 2: COPY("m.tr", s)
  | 3: COPY("o.tr", s)
  END
END File;

(* A child: troff over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  I.Init("ps");
  TroffTypeset.Init;
  IF ~W.Init(RoffStrings.New(FontDir), "ps") THEN RoffDiag.Exit(1) END;
  O.Init; Dt.Init; L.Init; Fi.Init; Tb.Init; Hy.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents, written to the working directory *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add(".nm 1");
  Add("one");
  Add(".br");
  Add("two");
  Add(".br");
  Add(".tm ln=\n(ln");
  Add(".nm +5 2 1 2");
  Add("Here is a long paragraph of words that runs on to several lines, so");
  Add("that some are numbered and some are not, as the step of two has it.");
  Add(".br");
  Add(".tm ln=\n(ln");
  Add(".nn 2");
  Add("skip");
  Add(".br");
  Add("skipped too");
  Add(".br");
  Add("numbered again");
  Add(".br");
  Add(".nn x");
  Add(".tm ln=\n(ln");
  Add("again");
  Add(".br");
  Add(".nm");
  Add("stopped");
  Add(".br");
  Add(".tm ln=\n(ln");
  Add(".ps 14");
  Add(".nm 98");
  Add(".ps 10");
  Add("big numbers");
  Add(".br");
  Add(".nf");
  Add("no adjust");
  Add("lines");
  Add(".fi");
  Add(".nm -5 0 -1 -2");
  Add("zero");
  Add(".br");
  Add(".tm ln=\n(ln");
  Add(".nm (0-5)");
  Add(".tm ln=\n(ln");
  Add("neg");
  Add(".br");
  Add(".nm 7 x");
  Add("step x");
  Add(".br");
  Add(".nm 1000");
  Add("past three");
  Add(".br");
  Add(".nm");
  Add(".ev 1");
  Add(".nm 1");
  Add("in env one");
  Add(".br");
  Add(".ev");
  Add("in env zero");
  Add(".br");
  Save("n.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add(".mc |");
  Add("Here is a long paragraph of words that runs on to several lines, so");
  Add("that each has its margin character.");
  Add(".br");
  Add(".mc * 0.5i");
  Add("star at half");
  Add(".br");
  Add(".mc + -1i");
  Add("plus at zero");
  Add(".br");
  Add(".mc");
  Add("none");
  Add(".br");
  Add(".mc #");
  Add("partial line");
  Add(".mc");
  Add("after removal");
  Add(".br");
  Add("next line");
  Add(".br");
  Add(".mc =");
  Add(".nf");
  Add("no adjust");
  Add(".fi");
  Add(".mc = x");
  Add("nonumb");
  Add(".br");
  Add(".in 1i");
  Add("indented");
  Add(".br");
  Add(".ce");
  Add("centred");
  Add(".mc");
  Add(".br");
  Save("m.tr");
  Begin;
  Add(".do xflag 3");
  Add(".output hello world");
  Add("text");
  Add(".output %22  quoted, \n(.l");
  Add(".output");
  Add(".output \fBbold\fP");
  Add(".output %22");
  Add(".tm done");
  Save("o.tr");
END Documents;

PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Documents;
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    File(k, s);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String(s); RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) THEN
      IF UnixProcesses.Wait(p, err) THEN
        IF p.exited THEN RoffOut.String("status ")
        ELSE RoffOut.String("signal ")
        END;
        RoffOut.Int(p.status)
      ELSE RoffOut.String(err.text)
      END
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln
  END;
  FOR k := 1 TO Scenarios DO File(k, s); Remove(s) END;
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffNmTest.
