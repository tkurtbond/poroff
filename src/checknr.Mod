MODULE checknr;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* checknr: checks troff input for unmatched macro pairs (.DS and .DE,
   .TS and .TE, ...), unmatched \s and \f changes, and unknown requests
   and macros.

   Ported from heirloom-doctools' checknr/checknr.c (all of it), at
   2e9b0c6, under its licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
	Use is subject to license terms.

	from OpenSolaris "checknr.c	1.8	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps (PLAN.md, Phase 3.3):
   - Everything but perror's message goes to standard output. Usage
     and the table limits exit 1, a file that can't be opened exits 1
     at once, and the rest exits 0.
   - Options come first, each its own argument, and only its second
     character counts ("-fz" is -f). -s turns off the \f checks too:
     the C tests "!sflag && line[++i] == 's'", so with -s the character
     tested for "f" is the backslash. -a and -c read their list from
     the fourth character on, the third being taken as the ".", and an
     option of two characters reads its list from the next argument,
     the C's arguments lying end to end in memory: "-c file" adds the
     command "ile" and still reads file. The list after the last
     argument is taken as empty, where the C reads the environment.
   - Only a line beginning with "." is a request; ". x" is an "Empty
     command", and its name, kept whole with its newline, is unknown
     too. ".de" adds the two characters after it.

   Three bugs of the C's are fixed (docs/user/differences.md, PLAN.md,
   decision 10):
   - The C's table of known commands is searched by halving, but it is
     not in order (".lc_ctype" follows ".lhang"), so some known
     commands are not found. Here it is sorted first.
   - The C reuses getline's buffer and reads past a line's end, a
     backslash, "\s" or "\f" at the end skipping its 0X, into what
     longer lines left there: ".de" with no name at the end of the
     input took its name from an earlier line, and "\s" at the end of a
     last line without a newline its size. Here the checks stop at the
     line's end (or a 0X in it), and ".de" with nothing after it is an
     illegal define wherever it is.
   - The C's stack of open pairs is indexed below 0 by an unmatched
     \s0 or \fP: the entry below reads as an \s, so the first unmatched
     \s0 was quietly taken, and the next reads memory below the heap
     (a segmentation fault with address randomization). Here an
     unmatched \s0 or \fP on an empty stack is reported. *)

IMPORT UnixErrors, RoffInput, RoffOut, RoffDiag, RoffArgs,
  S := RoffStrings;

CONST
  MaxBr = 100;  (* pairs known *)
  MaxCmds = 500;  (* commands known *)
  MacSize = 512;
  SZ = 0;  (* br's \s and .sz *)
  FT = 1;  (* br's \f and .ft *)
  FirstSize = 128;  (* line's first size *)
  (* 0Xs after a buffer: Addcmd cuts a name 2 past where it starts, and
     -a and -c read the 0X after the last argument *)
  Margin = 4;

TYPE
  Entry = RECORD
    opno: INTEGER;  (* the pair's index in br *)
    pl: INTEGER;  (* \s's sign or " ", 1 for \f, 0 for a request *)
    parm: INTEGER;  (* \s's size, \f's font *)
    lno: INTEGER  (* the line it was opened on *)
  END;
  Entries = POINTER TO ARRAY OF Entry;
  BrPair = RECORD op, cl: S.String END;
  Mac = ARRAY MacSize OF CHAR;

VAR
  stk: Entries;  (* the stack of open pairs *)
  stktop: INTEGER;  (* -1 when it is empty *)
  br: ARRAY MaxBr OF BrPair;  (* op NIL after the last *)
  nbr: INTEGER;  (* while br is first filled *)
  knowncmds: ARRAY MaxCmds OF S.String;
  ncmds: INTEGER;
  slot: INTEGER;  (* where Binsrch would have found its command *)
  line: S.String;  (* the line, its 0X, then 0Xs *)
  used: LONGINT;  (* the bytes of line that may not be 0X *)
  lineno: INTEGER;
  cfilename: S.String;
  nfiles: INTEGER;
  fflag, sflag: BOOLEAN;

(* s[i], or 0X past s's end *)
PROCEDURE Ch(s-: ARRAY OF CHAR; i: LONGINT): CHAR;
BEGIN
  IF i < LEN(s) THEN RETURN s[i] END;
  RETURN 0X
END Ch;

(* strcmp(a, b) = 0 *)
PROCEDURE Eq(a-, b-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (Ch(a, i) = Ch(b, i)) & (Ch(a, i) # 0X) DO INC(i) END;
  RETURN Ch(a, i) = Ch(b, i)
END Eq;

PROCEDURE IsDigit(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c >= "0") & (c <= "9")
END IsDigit;

(* strcmp(a, b), its bytes unsigned: below 0, 0 or above *)
PROCEDURE Compare(a-, b-: ARRAY OF CHAR): INTEGER;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (Ch(a, i) = Ch(b, i)) & (Ch(a, i) # 0X) DO INC(i) END;
  RETURN ORD(Ch(a, i)) - ORD(Ch(b, i))
END Compare;

(* s[start .. start+len-1], 0Xs and all, as a String *)
PROCEDURE Copy(s-: ARRAY OF CHAR; start, len: LONGINT): S.String;
  VAR r: S.String; i: LONGINT;
BEGIN
  NEW(r, len + 1);
  FOR i := 0 TO len - 1 DO r[i] := s[start + i] END;
  r[len] := 0X;
  RETURN r
END Copy;

(* The rest of the program's output, then the exit *)
PROCEDURE Usage;
BEGIN
  RoffOut.String("Usage: checknr -s -f -a.xx.yy.xx.yy... -c.xx.xx.xx...");
  RoffOut.Ln;
  RoffDiag.Exit(1)
END Usage;

(* The index of mac in knowncmds, which is in Compare's order, or -1,
   with slot where it would go *)
PROCEDURE Binsrch(mac-: ARRAY OF CHAR): INTEGER;
  VAR top, bot, mid, d: INTEGER;
BEGIN
  top := ncmds - 1; bot := 0;
  WHILE top >= bot DO
    mid := (top + bot) DIV 2;
    d := Compare(knowncmds[mid]^, mac);
    IF d = 0 THEN RETURN mid END;
    IF d < 0 THEN bot := mid + 1 ELSE top := mid - 1 END
  END;
  slot := bot;
  RETURN -1
END Binsrch;

(* Adds mac to knowncmds, where Binsrch ended *)
PROCEDURE Addmac(mac-: ARRAY OF CHAR);
  VAR i: INTEGER;
BEGIN
  IF Binsrch(mac) >= 0 THEN RETURN END;
  IF ncmds >= MaxCmds THEN
    RoffOut.String("Only "); RoffOut.Int(MaxCmds);
    RoffOut.String(" known commands allowed"); RoffOut.Ln;
    RoffDiag.Exit(1)
  END;
  FOR i := ncmds TO slot + 1 BY -1 DO knowncmds[i] := knowncmds[i - 1] END;
  knowncmds[slot] := S.New(mac);
  INC(ncmds)
END Addmac;

(* The top of the stack, if it is an opno: FALSE if it is empty *)
PROCEDURE TopIs(opno: INTEGER): BOOLEAN;
BEGIN
  RETURN (stktop >= 0) & (stk[stktop].opno = opno)
END TopIs;

PROCEDURE Push(opno, pl, parm: INTEGER);
  VAR b: Entries; i: LONGINT;
BEGIN
  INC(stktop);
  IF stktop >= LEN(stk^) THEN
    NEW(b, 2 * LEN(stk^));
    FOR i := 0 TO LEN(stk^) - 1 DO b[i] := stk[i] END;
    stk := b
  END;
  stk[stktop].opno := opno; stk[stktop].pl := pl;
  stk[stktop].parm := parm; stk[stktop].lno := lineno
END Push;

(* The next line, with its newline if it has one, into line: FALSE at
   the end. Every byte after the line is 0X, so that nothing is seen of
   an earlier one (the C's bug). *)
PROCEDURE Getline(r: RoffInput.Reader): BOOLEAN;
  VAR ch: CHAR; len, i: LONGINT; b: S.String;
BEGIN
  IF line = NIL THEN NEW(line, FirstSize + Margin); used := 0 END;
  len := 0;
  LOOP
    IF ~RoffInput.Read(r, ch) THEN EXIT END;
    IF len + 1 >= LEN(line^) - Margin THEN
      NEW(b, 2 * LEN(line^));
      FOR i := 0 TO len - 1 DO b[i] := line[i] END;
      FOR i := len TO LEN(b^) - 1 DO b[i] := 0X END;
      line := b; used := len
    END;
    line[len] := ch; INC(len);
    IF ch = 0AX THEN EXIT END
  END;
  FOR i := len TO used - 1 DO line[i] := 0X END;
  (* Addcmd may write a 0X up to 2 past the end *)
  used := len + 3;
  RETURN len > 0
END Getline;

(* The start of a message: "file: " if there are several, the line *)
PROCEDURE Pe(n: INTEGER);
BEGIN
  IF nfiles > 1 THEN RoffOut.String(cfilename^); RoffOut.String(": ") END;
  RoffOut.Int(n); RoffOut.String(": ")
END Pe;

(* Entry i as it was opened *)
PROCEDURE Prop(i: INTEGER);
BEGIN
  IF stk[i].pl = 0 THEN
    RoffOut.Char("."); RoffOut.String(br[stk[i].opno].op^)
  ELSIF stk[i].opno = SZ THEN
    RoffOut.String("\s"); RoffOut.Char(CHR(stk[i].pl)); RoffOut.Int(stk[i].parm)
  ELSIF stk[i].opno = FT THEN
    RoffOut.String("\f"); RoffOut.Char(CHR(stk[i].parm))
  ELSE
    (* the C's, though nothing pushes such an entry *)
    RoffOut.String("Bug: stk["); RoffOut.Int(i); RoffOut.String("].opno = ");
    RoffOut.Int(stk[i].opno); RoffOut.String(" = .");
    RoffOut.String(br[stk[i].opno].op^); RoffOut.String(", .");
    RoffOut.String(br[stk[i].opno].cl^)
  END
END Prop;

PROCEDURE Complain(i: INTEGER);
BEGIN
  Pe(stk[i].lno); RoffOut.String("Unmatched "); Prop(i); RoffOut.Ln
END Complain;

(* mac closes a pair, but not the one on top *)
PROCEDURE Nomatch(mac-: ARRAY OF CHAR);
  VAR i, j: INTEGER;
BEGIN
  (* A match further down suggests that what lies between was meant to
     match itself *)
  FOR j := stktop TO 0 BY -1 DO
    IF Eq(mac, br[stk[j].opno].cl^) THEN
      IF j = stktop - 2 THEN
        (* \fx ... \fR is let pass *)
        IF (stk[j + 1].opno = FT) & (stk[j + 1].parm # ORD("R"))
            & (stk[j + 2].opno = FT) & (stk[j + 2].parm = ORD("R")) THEN
          stktop := j - 1; RETURN
        END;
        (* two unmatched, likely meant to match each other *)
        Pe(stk[j + 1].lno); Prop(j + 1);
        RoffOut.String(" does not match "); RoffOut.Int(stk[j + 2].lno);
        RoffOut.String(": "); Prop(j + 2); RoffOut.Ln
      ELSE
        FOR i := j + 1 TO stktop DO Complain(i) END
      END;
      stktop := j - 1; RETURN
    END
  END;
  Pe(lineno); RoffOut.String("Unmatched ."); RoffOut.String(mac);
  RoffOut.Ln
END Nomatch;

PROCEDURE Chkcmd(mac-: ARRAY OF CHAR);
  VAR i: INTEGER;
BEGIN
  IF (stktop >= 0) & Eq(mac, br[stk[stktop].opno].cl^) THEN
    DEC(stktop)
  ELSE
    (* an opener, or a closer out of place; none is both *)
    i := 0;
    LOOP
      IF br[i].op = NIL THEN EXIT END;
      IF Eq(mac, br[i].op^) THEN Push(i, 0, 0); EXIT END;
      IF Eq(mac, br[i].cl^) THEN Nomatch(mac); EXIT END;
      INC(i)
    END
  END
END Chkcmd;

PROCEDURE Checkknown(mac-: ARRAY OF CHAR);
BEGIN
  IF Eq(mac, ".") OR (Binsrch(mac) >= 0)
      OR (mac[0] = "\") & (mac[1] = 22X) THEN  (* a comment *)
    RETURN
  END;
  Pe(lineno); RoffOut.String("Unknown command: ."); RoffOut.String(mac);
  RoffOut.Ln
END Checkknown;

(* A ".de" line: the name after it is known. As the C, this cuts the
   name in the buffer. *)
PROCEDURE Addcmd;
  VAR m: LONGINT; mac: ARRAY 3 OF CHAR;
BEGIN
  (* the C read on from line[4] even where line[3] ended the line *)
  IF line[3] = 0X THEN m := 3
  ELSE m := 4; WHILE S.IsSpace(line[m]) DO INC(m) END
  END;
  IF line[m] = 0X THEN
    Pe(lineno); RoffOut.String("illegal define: "); RoffOut.String(line^);
    RoffOut.Ln;
    RETURN
  END;
  line[m + 2] := 0X;
  IF S.IsSpace(line[m + 1]) OR (line[m + 1] = "\") THEN line[m + 1] := 0X END;
  mac[0] := line[m]; mac[1] := line[m + 1]; mac[2] := 0X;
  Addmac(mac)
END Addcmd;

PROCEDURE Process(r: RoffInput.Reader);
  VAR i: LONGINT; n: HUGEINT; pl, k: INTEGER; mac: Mac; s: BOOLEAN;
BEGIN
  stktop := -1;
  lineno := 1;
  WHILE Getline(r) DO
    IF line[0] = "." THEN
      (* strncpy(mac, line + 1, sizeof mac - 1), then the name cut at
         the first blank after its first character *)
      i := 0;
      WHILE (i < MacSize - 1) & (line[i + 1] # 0X) DO
        mac[i] := line[i + 1]; INC(i)
      END;
      WHILE i < MacSize DO mac[i] := 0X; INC(i) END;
      IF S.IsSpace(mac[0]) THEN
        Pe(lineno); RoffOut.String("Empty command"); RoffOut.Ln
      ELSE
        i := 1;
        WHILE mac[i] # 0X DO
          IF S.IsSpace(mac[i]) THEN mac[i] := 0X ELSE INC(i) END
        END
      END;
      Checkknown(mac);
      IF Eq(mac, "de") THEN Addcmd END;
      Chkcmd(mac)
    END;

    (* \s and \f, unless after a backslash; the line's end (or a 0X in
       it) ends the scan, wherever it comes *)
    i := 0;
    LOOP
      IF line[i] = 0X THEN EXIT END;
      IF (line[i] = "\") & ((i = 0) OR (line[i - 1] # "\")) THEN
        s := FALSE;
        IF ~sflag THEN
          INC(i);
          IF line[i] = 0X THEN EXIT END;
          s := line[i] = "s"
        END;
        IF s THEN
          INC(i);
          IF line[i] = 0X THEN EXIT END;
          pl := ORD(line[i]);
          IF IsDigit(line[i]) THEN n := pl - ORD("0"); pl := ORD(" ")
          ELSE n := 0
          END;
          INC(i);
          WHILE IsDigit(line[i]) DO
            (* in 32 bits, as the C's int wraps *)
            n := (10 * n + ORD(line[i]) - ORD("0")) MOD 100000000H;
            IF n >= 80000000H THEN n := n - 100000000H END;
            INC(i)
          END;
          DEC(i);
          IF n = 0 THEN
            IF TopIs(SZ) THEN DEC(stktop)
            ELSE Pe(lineno); RoffOut.String("unmatched \s0"); RoffOut.Ln
            END
          ELSE
            Push(SZ, pl, SHORT(n))
          END
        ELSIF ~fflag & (line[i] = "f") THEN
          INC(i);
          IF line[i] = 0X THEN EXIT END;
          k := ORD(line[i]);
          IF k = ORD("P") THEN
            IF TopIs(FT) THEN DEC(stktop)
            ELSE Pe(lineno); RoffOut.String("unmatched \fP"); RoffOut.Ln
            END
          ELSE
            Push(FT, 1, k)
          END
        END
      END;
      INC(i)
    END;
    INC(lineno)
  END;
  FOR k := stktop TO 0 BY -1 DO Complain(k) END
END Process;

PROCEDURE Pair(op, cl: ARRAY OF CHAR);
BEGIN
  br[nbr].op := S.New(op); br[nbr].cl := S.New(cl); INC(nbr)
END Pair;

PROCEDURE Cmd(name: ARRAY OF CHAR);
BEGIN
  knowncmds[ncmds] := S.New(name); INC(ncmds)
END Cmd;

(* br, in the C's order, and knowncmds, sorted *)
PROCEDURE InitTables;
  VAR i, j: INTEGER; p: S.String;
BEGIN
  FOR i := 0 TO MaxBr - 1 DO br[i].op := NIL; br[i].cl := NIL END;
  nbr := 0;
  Pair("sz", "sz");
  Pair("ft", "ft");
  Pair("AL", "LE");
  Pair("AS", "AE");
  Pair("BL", "LE");
  Pair("BS", "BE");
  Pair("DF", "DE");
  Pair("DL", "LE");
  Pair("DS", "DE");
  Pair("FS", "FE");
  Pair("ML", "LE");
  Pair("NS", "NE");
  Pair("RL", "LE");
  Pair("VL", "LE");
  Pair("AB", "AE");
  Pair("BD", "DE");
  Pair("CD", "DE");
  Pair("DS", "DE");
  Pair("FS", "FE");
  Pair("ID", "DE");
  Pair("KF", "KE");
  Pair("KS", "KE");
  Pair("LD", "DE");
  Pair("LG", "NL");
  Pair("QS", "QE");
  Pair("RS", "RE");
  Pair("SM", "NL");
  Pair("XA", "XE");
  Pair("XS", "XE");
  Pair("(b", ")b");
  Pair("(c", ")c");
  Pair("(d", ")d");
  Pair("(f", ")f");
  Pair("(l", ")l");
  Pair("(q", ")q");
  Pair("(x", ")x");
  Pair("(z", ")z");
  Pair("EQ", "EN");
  Pair("TS", "TE");
  Pair("[", "]");
  ncmds := 0;
  Cmd("$c"); Cmd("$f"); Cmd("$h"); Cmd("$p"); Cmd("$s"); Cmd("(b");
  Cmd("(c"); Cmd("(d"); Cmd("(f"); Cmd("(l"); Cmd("(q"); Cmd("(t");
  Cmd("(x"); Cmd("(z"); Cmd(")b"); Cmd(")c"); Cmd(")d"); Cmd(")f");
  Cmd(")l"); Cmd(")q"); Cmd(")t"); Cmd(")x"); Cmd(")z"); Cmd("++");
  Cmd("+c"); Cmd("1C"); Cmd("1c"); Cmd("2C"); Cmd("2c"); Cmd("@(");
  Cmd("@)"); Cmd("@C"); Cmd("@D"); Cmd("@F"); Cmd("@I"); Cmd("@M");
  Cmd("@c"); Cmd("@e"); Cmd("@f"); Cmd("@h"); Cmd("@m"); Cmd("@n");
  Cmd("@o"); Cmd("@p"); Cmd("@r"); Cmd("@t"); Cmd("@z"); Cmd("AB");
  Cmd("AE"); Cmd("AF"); Cmd("AI"); Cmd("AL"); Cmd("AM"); Cmd("AS");
  Cmd("AT"); Cmd("AU"); Cmd("AX"); Cmd("B"); Cmd("B1"); Cmd("B2");
  Cmd("BD"); Cmd("BE"); Cmd("BG"); Cmd("BL"); Cmd("BS"); Cmd("BT");
  Cmd("BX"); Cmd("C1"); Cmd("C2"); Cmd("CD"); Cmd("CM"); Cmd("CT");
  Cmd("D"); Cmd("DA"); Cmd("DE"); Cmd("DF"); Cmd("DL"); Cmd("DS");
  Cmd("DT"); Cmd("EC"); Cmd("EF"); Cmd("EG"); Cmd("EH"); Cmd("EM");
  Cmd("EN"); Cmd("EQ"); Cmd("EX"); Cmd("FA"); Cmd("FD"); Cmd("FE");
  Cmd("FG"); Cmd("FJ"); Cmd("FK"); Cmd("FL"); Cmd("FN"); Cmd("FO");
  Cmd("FQ"); Cmd("FS"); Cmd("FV"); Cmd("FX"); Cmd("H"); Cmd("HC");
  Cmd("HD"); Cmd("HM"); Cmd("HO"); Cmd("HU"); Cmd("I"); Cmd("ID");
  Cmd("IE"); Cmd("IH"); Cmd("IM"); Cmd("IP"); Cmd("IX"); Cmd("IZ");
  Cmd("KD"); Cmd("KE"); Cmd("KF"); Cmd("KQ"); Cmd("KS"); Cmd("LB");
  Cmd("LC"); Cmd("LD"); Cmd("LE"); Cmd("LG"); Cmd("LI"); Cmd("LP");
  Cmd("MC"); Cmd("ME"); Cmd("MF"); Cmd("MH"); Cmd("ML"); Cmd("MR");
  Cmd("MT"); Cmd("ND"); Cmd("NE"); Cmd("NH"); Cmd("NL"); Cmd("NP");
  Cmd("NS"); Cmd("OF"); Cmd("OH"); Cmd("OK"); Cmd("OP"); Cmd("P");
  Cmd("P1"); Cmd("PF"); Cmd("PH"); Cmd("PP"); Cmd("PT"); Cmd("PX");
  Cmd("PY"); Cmd("QE"); Cmd("QP"); Cmd("QS"); Cmd("R"); Cmd("RA");
  Cmd("RC"); Cmd("RE"); Cmd("RL"); Cmd("RP"); Cmd("RQ"); Cmd("RS");
  Cmd("RT"); Cmd("S"); Cmd("S0"); Cmd("S2"); Cmd("S3"); Cmd("SA");
  Cmd("SG"); Cmd("SH"); Cmd("SK"); Cmd("SM"); Cmd("SP"); Cmd("SY");
  Cmd("T&"); Cmd("TA"); Cmd("TB"); Cmd("TC"); Cmd("TD"); Cmd("TE");
  Cmd("TH"); Cmd("TL"); Cmd("TM"); Cmd("TP"); Cmd("TQ"); Cmd("TR");
  Cmd("TS"); Cmd("TX"); Cmd("UL"); Cmd("US"); Cmd("UX"); Cmd("VL");
  Cmd("WC"); Cmd("WH"); Cmd("XA"); Cmd("XD"); Cmd("XE"); Cmd("XF");
  Cmd("XK"); Cmd("XP"); Cmd("XS"); Cmd("["); Cmd("[-"); Cmd("[0");
  Cmd("[1"); Cmd("[2"); Cmd("[3"); Cmd("[4"); Cmd("[5"); Cmd("[<");
  Cmd("[>"); Cmd("[]"); Cmd("]"); Cmd("]-"); Cmd("]<"); Cmd("]>");
  Cmd("]["); Cmd("ab"); Cmd("ac"); Cmd("ad"); Cmd("af"); Cmd("am");
  Cmd("ar"); Cmd("as"); Cmd("b"); Cmd("ba"); Cmd("bc"); Cmd("bd");
  Cmd("bi"); Cmd("bl"); Cmd("bp"); Cmd("br"); Cmd("bx"); Cmd("c.");
  Cmd("c2"); Cmd("cc"); Cmd("ce"); Cmd("cf"); Cmd("ch"); Cmd("chop");
  Cmd("cs"); Cmd("ct"); Cmd("cu"); Cmd("da"); Cmd("de"); Cmd("di");
  Cmd("dl"); Cmd("dn"); Cmd("do"); Cmd("ds"); Cmd("dt"); Cmd("dw");
  Cmd("dy"); Cmd("ec"); Cmd("ef"); Cmd("eh"); Cmd("el"); Cmd("em");
  Cmd("eo"); Cmd("ep"); Cmd("ev"); Cmd("evc"); Cmd("ex");
  Cmd("fallback"); Cmd("fc"); Cmd("feature"); Cmd("fi"); Cmd("fl");
  Cmd("flig"); Cmd("fo"); Cmd("fp"); Cmd("ft"); Cmd("ftr"); Cmd("fz");
  Cmd("fzoom"); Cmd("hc"); Cmd("he"); Cmd("hidechar"); Cmd("hl");
  Cmd("hp"); Cmd("ht"); Cmd("hw"); Cmd("hx"); Cmd("hy"); Cmd("hylang");
  Cmd("i"); Cmd("ie"); Cmd("if"); Cmd("ig"); Cmd("in"); Cmd("ip");
  Cmd("it"); Cmd("ix"); Cmd("kern"); Cmd("kernafter");
  Cmd("kernbefore"); Cmd("kernpair"); Cmd("lc"); Cmd("lg");
  Cmd("lhang"); Cmd("lc_ctype"); Cmd("li"); Cmd("ll"); Cmd("ln");
  Cmd("lo"); Cmd("lp"); Cmd("ls"); Cmd("lt"); Cmd("m1"); Cmd("m2");
  Cmd("m3"); Cmd("m4"); Cmd("mc"); Cmd("mk"); Cmd("mo"); Cmd("n1");
  Cmd("n2"); Cmd("na"); Cmd("ne"); Cmd("nf"); Cmd("nh"); Cmd("nl");
  Cmd("nm"); Cmd("nn"); Cmd("np"); Cmd("nr"); Cmd("ns"); Cmd("nx");
  Cmd("of"); Cmd("oh"); Cmd("os"); Cmd("pa"); Cmd("papersize");
  Cmd("pc"); Cmd("pi"); Cmd("pl"); Cmd("pm"); Cmd("pn"); Cmd("po");
  Cmd("pp"); Cmd("ps"); Cmd("q"); Cmd("r"); Cmd("rb"); Cmd("rd");
  Cmd("re"); Cmd("recursionlimit"); Cmd("return"); Cmd("rhang");
  Cmd("rm"); Cmd("rn"); Cmd("ro"); Cmd("rr"); Cmd("rs"); Cmd("rt");
  Cmd("sb"); Cmd("sc"); Cmd("sh"); Cmd("shift"); Cmd("sk"); Cmd("so");
  Cmd("sp"); Cmd("ss"); Cmd("st"); Cmd("sv"); Cmd("sz"); Cmd("ta");
  Cmd("tc"); Cmd("th"); Cmd("ti"); Cmd("tl"); Cmd("tm"); Cmd("tp");
  Cmd("tr"); Cmd("track"); Cmd("u"); Cmd("uf"); Cmd("uh"); Cmd("ul");
  Cmd("vs"); Cmd("wh"); Cmd("xflag"); Cmd("xp"); Cmd("yr");
  (* The C's list is nearly in order; sorting it is cheap *)
  FOR i := 1 TO ncmds - 1 DO
    p := knowncmds[i]; j := i;
    WHILE (j > 0) & (Compare(knowncmds[j - 1]^, p^) > 0) DO
      knowncmds[j] := knowncmds[j - 1]; DEC(j)
    END;
    knowncmds[j] := p
  END
END InitTables;

(* -a's and -c's lists, and the files *)
PROCEDURE Main;
  VAR args: S.String; start: POINTER TO ARRAY OF LONGINT;
    a, i, total: LONGINT; cp, cq: LONGINT; c: CHAR; arg, m: S.String;
    r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  (* The arguments end to end, each with its 0X, as the C has them in
     memory, so that "-a" and "-c" can read on into the next *)
  NEW(start, RoffArgs.count + 1);
  total := 0;
  FOR a := 0 TO RoffArgs.count - 1 DO
    arg := RoffArgs.Get(SHORT(a));
    start[a] := total; INC(total, S.Length(arg^) + 1)
  END;
  start[RoffArgs.count] := total;
  NEW(args, total + Margin);
  FOR i := 0 TO LEN(args^) - 1 DO args[i] := 0X END;
  FOR a := 0 TO RoffArgs.count - 1 DO
    arg := RoffArgs.Get(SHORT(a));
    FOR i := 0 TO S.Length(arg^) - 1 DO args[start[a] + i] := arg[i] END
  END;

  a := 1;
  WHILE (a < RoffArgs.count) & (args[start[a]] = "-") DO
    CASE args[start[a] + 1] OF
    | "a":
      i := 0; WHILE br[i].op # NIL DO INC(i) END;
      cp := start[a] + 3;
      WHILE args[cp] # 0X DO
        IF i >= MaxBr - 3 THEN
          RoffOut.String("Only "); RoffOut.Int(MaxBr DIV 2);
          RoffOut.String(" known pairs allowed"); RoffOut.Ln;
          RoffDiag.Exit(1)
        END;
        cq := cp; WHILE (args[cq] # 0X) & (args[cq] # ".") DO INC(cq) END;
        IF args[cq] # "." THEN Usage END;
        br[i].op := Copy(args^, cp, cq - cp);
        cp := cq + 1;
        cq := cp; WHILE (args[cq] # 0X) & (args[cq] # ".") DO INC(cq) END;
        c := args[cq];
        br[i].cl := Copy(args^, cp, cq - cp);
        IF c # 0X THEN cp := cq + 1 ELSE cp := cq END;
        (* known pairs are known commands too *)
        Addmac(br[i].op^); Addmac(br[i].cl^);
        INC(i)
      END
    | "c":
      cp := start[a] + 3;
      WHILE args[cp] # 0X DO
        cq := cp; WHILE (args[cq] # 0X) & (args[cq] # ".") DO INC(cq) END;
        c := args[cq];
        m := Copy(args^, cp, cq - cp); Addmac(m^);
        IF c # 0X THEN cp := cq + 1 ELSE cp := cq END
      END
    | "f": fflag := TRUE
    | "s": sflag := TRUE
    ELSE
      Usage
    END;
    INC(a)
  END;

  nfiles := SHORT(RoffArgs.count - a);
  IF nfiles > 0 THEN
    WHILE a < RoffArgs.count DO
      cfilename := RoffArgs.Get(SHORT(a));
      IF ~RoffInput.Open(cfilename^, r, err) THEN
        RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln; RoffDiag.End;
        RoffDiag.Exit(1)
      END;
      Process(r); RoffInput.Close(r);
      INC(a)
    END
  ELSE
    cfilename := S.New("stdin");
    Process(RoffInput.OpenStdin("stdin"))
  END
END Main;

BEGIN
  NEW(stk, 100);
  ncmds := 0; fflag := FALSE; sflag := FALSE; line := NIL;
  InitTables;
  Main;
  RoffDiag.Exit(0)
END checknr.
