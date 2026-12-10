MODULE TroffWidthTest;
(* Tests of widths, sizes and fonts, TroffWidth (and TroffFonts' mounting
   of devps): \w of plain text, kerned pairs, spaces, vertical and
   horizontal motions, and changes of size and font within it, with the
   registers it sets (ct, sb, st, rst, rsb); .ps with each kind of
   argument and none; \s in each of its forms; .ft by name, by
   position, P and none, of a font not there; \f in its forms; .fp;
   and the registers of sizes and fonts (.s, .ps, .psr, .sr, .f, .b,
   .w, .fp, .ss, .sss, .minss, .letss, .fzoom, .ascender, .descender).
   a.tr is read with xflag 3, b.tr with troff's default, 1, where \f[
   is a font named [.

   As in TroffStringsTest, each scenario is run as a child, which reads
   its file as troff -z does, through TroffMain.Run, with devps's fonts
   from the build tree. Its expected messages and statuses are the
   reference troff's (191015-2e9b0c6, on atla, 2026-12-09), troff -z
   with each scenario's file in C.UTF-8, the font directory in its
   messages the one the test reads, apart from three differences the
   user chose (docs/user/differences.md; PLAN.md, Phase 7.5, chunk 1),
   checked by hand. First, an unterminated \w'abc ends at the newline,
   which is put back after the width: .nr a gets 13880, and the next
   line is read as itself, as the text line x \w'ab ends at its own
   newline (#1a). Second, .if F CI finds CI without mounting it, so
   .fp stays 11, and .if F QQ writes nothing (#2b). Third, .ft XX and
   \f[ (under xflag 1, a font named [) write "Can't load font" once
   (#3b). The text line is one the test's text hook gets, which troff
   -z doesn't write.

   The documents:

     a.tr:
     .do xflag 3
     .nr a \w'Hello'
     .tm w=\na ct=\n[ct] sb=\n[sb] st=\n[st] .w=\n[.w] rst=\n[rst] rsb=\n[rsb]
     .nr a \w'AV'
     .nr b \w'To'
     .nr c \w'a b c'
     .tm AV=\na To=\nb sp=\nc
     .tm .s=\n[.s] .ps=\n[.ps] .f=\n[.f] .psr=\n[.psr] .sr=\n[.sr]
     .ft B
     .ps 12
     .nr a \w'Hello'
     .tm B12 w=\na .f=\n[.f] .s=\n[.s] .b=\n[.b]
     .ft I
     .nr a \w'Hello'
     .tm I \na .f=\n[.f]
     .ft P
     .tm P .f=\n[.f]
     .ft
     .tm bare .f=\n[.f]
     .ps
     .tm bare ps .s=\n[.s]
     .nr a \w'x\v'-0.25m'y\v'0.25m'z'
     .tm v \na sb=\n[sb] st=\n[st] ct=\n[ct] rst=\n[rst] rsb=\n[rsb]
     .ft HB
     .nr a \w'Hello'
     .tm HB \na .f=\n[.f]
     .ft CW
     .nr a \w'Hello'
     .tm CW \na .f=\n[.f]
     .ft XX
     .tm XX .f=\n[.f]
     .ft R
     .ps 7.3
     .tm .s=\n[.s] .ps=\n[.ps] .psr=\n[.psr] .sr=\n[.sr]
     .ps +2
     .tm .s=\n[.s]
     .ps -1
     .tm .s=\n[.s]
     .ps 0
     .tm .s=\n[.s]
     .ps 10
     .nr a \w'\s8ab\s0cd'
     .nr b \w'\s(12ab'
     .nr c \w'\s+2ab\s-2ab'
     .nr d \w'\s[14]ab'
     .nr e \w'\s'9'ab'
     .nr f \w'\s+(12a'
     .tm esc \na \nb \nc \nd \ne \nf .s=\n[.s]
     .nr a \w'\fBab\fP\f(HBab\f[CW]ab'
     .nr b \w'a\fBb'
     .tm font \na \nb .f=\n[.f]
     .tm .ss=\n[.ss] .sss=\n[.sss] .minss=\n[.minss] .letss=\n[.letss] .fp=\n[.fp] .b=\n[.b] .fzoom=\n[.fzoom]
     .tm asc=\n[.ascender] desc=\n[.descender]
     .nr a \w'Ty'
     .tm Ty \na rst=\n[rst] rsb=\n[rsb] ct=\n[ct]
     .fp 5 CW
     .ft 5
     .nr a \w'abc'
     .tm fp5 \na .f=\n[.f] .fp=\n[.fp]
     .ft R
     .nr a \w'\h'1i'a\0b\|c\^d'
     .nr b \w'\h'-3p''
     .nr c \w'\&'
     .tm mot \na \nb \nc
     .if F B .tm has B
     .if !F QQ .tm no QQ
     .nr a \w'abc
     .tm unterminated \na
     .ps 11.5p
     .tm .s=\n[.s] .ps=\n[.ps]
     .ps 2i
     .tm .s=\n[.s]
     .ps 10
     .nr a \w'\s0x'
     .tm s0 \na
     .if F CI .tm has CI
     .if !F QQ .tm no QQ again
     .tm fp=\n[.fp]
     x \w'ab
     .tm text done

     b.tr:
     .nr a \w'\s8ab\s0cd'
     .nr b \w'\s(12ab'
     .nr c \w'\s+2ab\s-2ab'
     .nr d \w'\s[14]ab'
     .nr e \w'\s+(12a\s-(12'
     .nr f \w'\s3x\s39y'
     .tm esc \na \nb \nc \nd \ne \nf
     .nr a \w'\f[CW]ab'
     .nr b \w'\fBab\fP\f(HBab'
     .tm font \na \nb
     .ps 7.3
     .nr a \n(.s
     .tm ps 7.3 \na
     .ps 2i
     .nr a \n(.s
     .tm ps 2i \na
     .ps 10
     .ft I
     .nr a \w'AV'
     .tm I AV \na
     .nr a \w'abc
     .tm after
     .tm end

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth;

CONST
  Scenarios = 2;
  Max = 4096;  (* a document's bytes *)
  FontDir = "../lib/poroff/doctools/font";  (* from build/test *)

VAR
  started: BOOLEAN;  (* a text line has begun the first page *)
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

(* A character of a line: printable ASCII as itself, else ? *)
PROCEDURE Put(i: C.Tchar);
VAR j: INTEGER;
BEGIN
  j := C.Cbits(i);
  IF (j >= 20H) & (j < 7FH) & ~C.IsMot(i) THEN RoffOut.Char(CHR(j))
  ELSE RoffOut.Char("?")
  END
END Put;

(* The hooks *)

PROCEDURE RealPage(): INTEGER;
BEGIN
  IF started THEN RETURN 1 END;
  RETURN 0
END RealPage;

(* text: the line from TroffInput.ch to its newline *)
PROCEDURE Text;
VAR i: C.Tchar;
BEGIN
  started := TRUE;
  RoffOut.String("text: ");
  i := I.Getch();
  WHILE C.Cbits(i) # 0AH DO Put(i); i := I.Getch() END;
  RoffOut.Ln;
  I.nlflg := TRUE;
  E.SetNel  (* the line begun anew, as the line builder will *)
END Text;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("a.tr", s)
  | 2: COPY("b.tr", s)
  END
END File;

(* A child: troff -z over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  T.text := Text;
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  IF ~W.Init(RoffStrings.New(FontDir), "ps") THEN RoffDiag.Exit(1) END;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nr a \w'Hello'");
  Add(".tm w=\na ct=\n[ct] sb=\n[sb] st=\n[st] .w=\n[.w] rst=\n[rst] rsb=\n[rsb]");
  Add(".nr a \w'AV'");
  Add(".nr b \w'To'");
  Add(".nr c \w'a b c'");
  Add(".tm AV=\na To=\nb sp=\nc");
  Add(".tm .s=\n[.s] .ps=\n[.ps] .f=\n[.f] .psr=\n[.psr] .sr=\n[.sr]");
  Add(".ft B");
  Add(".ps 12");
  Add(".nr a \w'Hello'");
  Add(".tm B12 w=\na .f=\n[.f] .s=\n[.s] .b=\n[.b]");
  Add(".ft I");
  Add(".nr a \w'Hello'");
  Add(".tm I \na .f=\n[.f]");
  Add(".ft P");
  Add(".tm P .f=\n[.f]");
  Add(".ft");
  Add(".tm bare .f=\n[.f]");
  Add(".ps");
  Add(".tm bare ps .s=\n[.s]");
  Add(".nr a \w'x\v'-0.25m'y\v'0.25m'z'");
  Add(".tm v \na sb=\n[sb] st=\n[st] ct=\n[ct] rst=\n[rst] rsb=\n[rsb]");
  Add(".ft HB");
  Add(".nr a \w'Hello'");
  Add(".tm HB \na .f=\n[.f]");
  Add(".ft CW");
  Add(".nr a \w'Hello'");
  Add(".tm CW \na .f=\n[.f]");
  Add(".ft XX");
  Add(".tm XX .f=\n[.f]");
  Add(".ft R");
  Add(".ps 7.3");
  Add(".tm .s=\n[.s] .ps=\n[.ps] .psr=\n[.psr] .sr=\n[.sr]");
  Add(".ps +2");
  Add(".tm .s=\n[.s]");
  Add(".ps -1");
  Add(".tm .s=\n[.s]");
  Add(".ps 0");
  Add(".tm .s=\n[.s]");
  Add(".ps 10");
  Add(".nr a \w'\s8ab\s0cd'");
  Add(".nr b \w'\s(12ab'");
  Add(".nr c \w'\s+2ab\s-2ab'");
  Add(".nr d \w'\s[14]ab'");
  Add(".nr e \w'\s'9'ab'");
  Add(".nr f \w'\s+(12a'");
  Add(".tm esc \na \nb \nc \nd \ne \nf .s=\n[.s]");
  Add(".nr a \w'\fBab\fP\f(HBab\f[CW]ab'");
  Add(".nr b \w'a\fBb'");
  Add(".tm font \na \nb .f=\n[.f]");
  Add(".tm .ss=\n[.ss] .sss=\n[.sss] .minss=\n[.minss] .letss=\n[.letss] .fp=\n[.fp] .b=\n[.b] .fzoom=\n[.fzoom]");
  Add(".tm asc=\n[.ascender] desc=\n[.descender]");
  Add(".nr a \w'Ty'");
  Add(".tm Ty \na rst=\n[rst] rsb=\n[rsb] ct=\n[ct]");
  Add(".fp 5 CW");
  Add(".ft 5");
  Add(".nr a \w'abc'");
  Add(".tm fp5 \na .f=\n[.f] .fp=\n[.fp]");
  Add(".ft R");
  Add(".nr a \w'\h'1i'a\0b\|c\^d'");
  Add(".nr b \w'\h'-3p''");
  Add(".nr c \w'\&'");
  Add(".tm mot \na \nb \nc");
  Add(".if F B .tm has B");
  Add(".if !F QQ .tm no QQ");
  Add(".nr a \w'abc");
  Add(".tm unterminated \na");
  Add(".ps 11.5p");
  Add(".tm .s=\n[.s] .ps=\n[.ps]");
  Add(".ps 2i");
  Add(".tm .s=\n[.s]");
  Add(".ps 10");
  Add(".nr a \w'\s0x'");
  Add(".tm s0 \na");
  Add(".if F CI .tm has CI");
  Add(".if !F QQ .tm no QQ again");
  Add(".tm fp=\n[.fp]");
  Add("x \w'ab");
  Add(".tm text done");
  Save("a.tr");
  Begin;
  Add(".nr a \w'\s8ab\s0cd'");
  Add(".nr b \w'\s(12ab'");
  Add(".nr c \w'\s+2ab\s-2ab'");
  Add(".nr d \w'\s[14]ab'");
  Add(".nr e \w'\s+(12a\s-(12'");
  Add(".nr f \w'\s3x\s39y'");
  Add(".tm esc \na \nb \nc \nd \ne \nf");
  Add(".nr a \w'\f[CW]ab'");
  Add(".nr b \w'\fBab\fP\f(HBab'");
  Add(".tm font \na \nb");
  Add(".ps 7.3");
  Add(".nr a \n(.s");
  Add(".tm ps 7.3 \na");
  Add(".ps 2i");
  Add(".nr a \n(.s");
  Add(".tm ps 2i \na");
  Add(".ps 10");
  Add(".ft I");
  Add(".nr a \w'AV'");
  Add(".tm I AV \na");
  Add(".nr a \w'abc");
  Add(".tm after");
  Add(".tm end");
  Save("b.tr")
END Documents;

(* The parent: each scenario run as a child, in turn *)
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
  I.realpage := RealPage; started := FALSE;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffWidthTest.
