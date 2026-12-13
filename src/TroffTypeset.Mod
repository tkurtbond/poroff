MODULE TroffTypeset;
(* TroffTypeset: the typesetter device, writing ditroff (TroffDev;
   PLAN.md, Phase 9.1, #1a). Its methods are t6.c's and t10.c's
   procedures, ported in TroffWidth, TroffFonts and TroffOut, which
   the shared code reaches through TroffDev.dev.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT C := TroffChars, Dev := TroffDev, W := TroffWidth,
  F := TroffFonts, Dt := TroffDitOut, FT := TroffFontTab;

TYPE
  Tchar = C.Tchar;
  Typesetter = POINTER TO RECORD (Dev.DeviceDesc) END;

PROCEDURE (d: Typesetter) Width*(c: Tchar): INTEGER;
BEGIN RETURN W.Width(c)
END Width;

PROCEDURE (d: Typesetter) KernAdjust*(c, e: Tchar): INTEGER;
BEGIN RETURN W.KernAdjust(c, e)
END KernAdjust;

PROCEDURE (d: Typesetter) Mchbits*;
BEGIN W.Mchbits
END Mchbits;

PROCEDURE (d: Typesetter) FindFt*(i: INTEGER; required: BOOLEAN): INTEGER;
BEGIN RETURN F.FindFt(i, required)
END FindFt;

PROCEDURE (d: Typesetter) Tr2un*(i, f: INTEGER): INTEGER;
BEGIN RETURN F.Tr2un(i, f)
END Tr2un;

PROCEDURE (d: Typesetter) CharCode*(name-: ARRAY OF CHAR): INTEGER;
BEGIN
  RETURN F.PsCode(name, TRUE) + FT.nchtab + 128 + 32 + 128 - 32 + FT.nchtab
END CharCode;

PROCEDURE (d: Typesetter) Ptout*(c: Tchar);
BEGIN Dt.Ptout(c)
END Ptout;

PROCEDURE (d: Typesetter) Ptlead*;
BEGIN Dt.Ptlead
END Ptlead;

PROCEDURE (d: Typesetter) NewPage*(n: INTEGER);
BEGIN Dt.NewPage(n)
END NewPage;

PROCEDURE (d: Typesetter) Pttrailer*;
BEGIN Dt.Pttrailer
END Pttrailer;

PROCEDURE (d: Typesetter) Dostop*(nofeed: BOOLEAN);
BEGIN Dt.Dostop(nofeed)
END Dostop;

(* Init: make the typesetter the device formatted for *)
PROCEDURE Init*;
VAR t: Typesetter;
BEGIN
  NEW(t); t.terminal := FALSE; Dev.dev := t
END Init;

END TroffTypeset.
