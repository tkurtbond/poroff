MODULE TroffNroffOutTest;
(* Tests of nroff's output (Phase 9.1, chunk 4): n10.c's ptout, move,
   plot, the overstruck bold, underlining (.ul, .cu, .uf and gettch's
   letters and digits), -h's tabs, twinit and twrest, .utf8conv, and
   the pieces of the shared files under NROFF that the output needs:
   lvmot, \b and \L in half-lines, \D'l' as \l and \L, .if n, and
   draw.c's corners of pic -n's lines.

   The documents are in test/nroff (pic1.tr and pic2.tr are pic -n's
   output of pic1.pic and pic2.pic; pic3.tr a .do in a picture). Each scenario is run as a child,
   which sets the terminal up and reads its document as nroff -T does,
   through TroffMain.Run, writing what nroff would. The expected
   output is the reference nroff's (191015-2e9b0c6, on atla,
   2026-12-12), nroff -T<term> [-h] <document> in C.UTF-8, which wrote
   no messages and exited with 0 on each; tools/mknroffout makes it.
   pic3.tr's alone is changed by hand, as the user chose (#2b, PLAN.md,
   Phase 9.1, chunk 4): its .do in a picture is -x's .do too, setting
   the string the reference leaves empty. text.tr's line of \[u00E9]
   and \[u4E2D] is changed too, as the user chose (#2b, PLAN.md,
   Phase 9.1, chunk 5): the reference reads \[uXXXX] only under
   .nr .g 1, and sets nothing for it otherwise; poroff reads it
   always, as groff does, giving what the reference does under
   .nr .g 1 ("é 中 wide中x").

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixErrors,
  UnixProcesses, I := TroffInput, E := TroffEnv, T := TroffMain,
  O := TroffOut, L := TroffLine, Fi := TroffFill, Tb := TroffTabs,
  Hy := TroffHyph, Pg := TroffPage, Terminal := TroffTerminal,
  CR := TroffCharReqs, Dr := TroffDraw, Pic := TroffPic;

CONST
  Scenarios = 29;
  Tables = "../lib/poroff/doctools/nterm/tab.";  (* from build/test *)
  Docs = "../../test/nroff/";

TYPE
  Name = ARRAY 16 OF CHAR;

VAR
  file, term: ARRAY Scenarios + 1 OF Name;
  hflag: ARRAY Scenarios + 1 OF BOOLEAN;
  n: INTEGER;

PROCEDURE Add(f, t: ARRAY OF CHAR; h: BOOLEAN);
BEGIN
  INC(n); COPY(f, file[n]); COPY(t, term[n]); hflag[n] := h
END Add;

(* Adds f on each of the six terminals that differ most *)
PROCEDURE AddSix(f: ARRAY OF CHAR);
BEGIN
  Add(f, "37", FALSE); Add(f, "lp", FALSE); Add(f, "locale", FALSE);
  Add(f, "2631", FALSE); Add(f, "tn300", FALSE); Add(f, "X", FALSE)
END AddSix;

(* Adds f on the three terminals that draw differently *)
PROCEDURE AddThree(f: ARRAY OF CHAR);
BEGIN
  Add(f, "37", FALSE); Add(f, "lp", FALSE); Add(f, "locale", FALSE)
END AddThree;

PROCEDURE Scenarios0;
BEGIN
  n := 0;
  Add("quotes.tr", "37", FALSE);
  AddSix("text.tr"); Add("text.tr", "37", TRUE);
  AddSix("layout.tr"); Add("layout.tr", "37", TRUE);
  Add("layout.tr", "locale", TRUE);
  AddThree("hello.tr"); AddThree("ifn.tr");
  AddThree("pic1.tr"); AddThree("pic2.tr"); Add("pic3.tr", "lp", FALSE);
  ASSERT(n = Scenarios)
END Scenarios0;

(* A child: nroff -T over scenario k's document *)
PROCEDURE Child(k: INTEGER);
VAR path: RoffStrings.String; status: INTEGER;
BEGIN
  path := RoffStrings.Concat(Docs, file[k]);
  Terminal.hflg := hflag[k];
  I.AddFile(path^);
  I.Init(term[k]);
  status := Terminal.Init(Tables, term[k], TRUE, TRUE, FALSE);
  IF status # 0 THEN RoffDiag.Exit(status) END;
  Dr.Init;
  O.Init;
  Terminal.InitOutput; Pic.Init;
  L.Init; Fi.Init; Tb.Init; Hy.Init; Pg.Init; CR.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String("== "); RoffOut.String(file[k]);
    RoffOut.String(" -T"); RoffOut.String(term[k]);
    IF hflag[k] THEN RoffOut.String(" -h") END;
    RoffOut.Ln; RoffOut.Flush;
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
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("nroff");
  Scenarios0;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffNroffOutTest.
