MODULE DpdfUrw;
(* DpdfUrw: where the URW base 35 fonts are, which dpdf embeds for the
   35 standard PostScript fonts (PLAN.md, Phase 16.4, chunk 3). Systems
   keep them in different directories and under two namings: URW's of
   2020 (NimbusRoman-Regular, as .otf, and .t1 with .afm) and of 2003
   (n021003l, as .pfb with .afm). The directories are URWFONTDIRS's,
   parted by colons, from the environment, else RoffConfig's (#1a).

   A font is looked for as its 2020 .otf in every directory, then its
   2020 .t1, then its 2003 .pfb (#2a): Debian keeps the .otf and the
   .t1 in two directories, and an OpenType font is embedded as the
   subset a document uses, a Type 1 font only whole (#3b). A Type 1
   font is taken only with its .afm beside it, which gives its
   descriptor and its glyphs' boxes.

   devpost's Varitimes (VR, VI, VB, VX) has no URW font: NimbusRoman's
   family, Varitimes being a Times, stands in for it, under the widths
   troff set it by, and is warned of (#1a, with a warning).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, RoffArgs, RoffConfig, DpostFont;

CONST
  (* the kinds of font file *)
  Otf* = 0;  (* OpenType, CFF outlines *)
  Pfa* = 1;  (* Type 1, as text: the 2020 .t1 *)
  Pfb* = 2;  (* Type 1, in PFB's segments: the 2003 .pfb *)

  NFonts = 39;  (* the 35, and Varitimes's four stand-ins *)

TYPE
  Found* = POINTER TO FoundDesc;
  FoundDesc* = RECORD
    kind-: INTEGER;
    path-: S.String;  (* the font file's *)
    data-: S.String; n-: LONGINT;  (* its bytes, data[0 .. n-1] *)
    afm-: S.String; afmN-: LONGINT;  (* a Type 1 font's AFM, else NIL *)
    serif-, symbolic-: BOOLEAN;  (* for the descriptor's flags *)
    standIn-: BOOLEAN  (* another font's, standing in for this one *)
  END;

  Entry = RECORD
    name, new, old: ARRAY 32 OF CHAR;  (* PostScript, 2020, 2003 *)
    serif, standIn: BOOLEAN
  END;

VAR
  table: ARRAY NFonts OF Entry;
  nTable: INTEGER;
  dirs: POINTER TO ARRAY OF S.String;
  nDirs: INTEGER;

PROCEDURE Add(name, new, old: ARRAY OF CHAR; serif: BOOLEAN);
BEGIN
  COPY(name, table[nTable].name); COPY(new, table[nTable].new);
  COPY(old, table[nTable].old); table[nTable].serif := serif;
  table[nTable].standIn := FALSE;
  INC(nTable)
END Add;

(* Font name has no URW font of its own: new's stands in for it *)
PROCEDURE AddStandIn(name, new, old: ARRAY OF CHAR);
BEGIN
  Add(name, new, old, TRUE); table[nTable - 1].standIn := TRUE
END AddStandIn;

(* The directories, from URWFONTDIRS or RoffConfig, read once *)
PROCEDURE ReadDirs;
  VAR list: S.String; i, j, k: LONGINT;
BEGIN
  list := RoffArgs.Getenv("URWFONTDIRS");
  IF list = NIL THEN list := S.New(RoffConfig.UrwFontDirs) END;
  k := 1; i := 0;
  WHILE list[i] # 0X DO
    IF list[i] = ":" THEN INC(k) END;
    INC(i)
  END;
  NEW(dirs, k); nDirs := 0; i := 0;
  LOOP
    j := i;
    WHILE (list[j] # 0X) & (list[j] # ":") DO INC(j) END;
    IF j > i THEN dirs[nDirs] := S.Sub(list^, i, j - i); INC(nDirs) END;
    IF list[j] = 0X THEN EXIT END;
    i := j + 1
  END
END ReadDirs;

(* Whether dir/stem.ext can be read, as f's font *)
PROCEDURE Try(dir, stem: S.String; ext: ARRAY OF CHAR; f: Found): BOOLEAN;
  VAR path, afm: S.String;
BEGIN
  path := S.Concat3(dir^, "/", stem^);
  afm := S.Concat(path^, ".afm");
  path := S.Concat(path^, ext);
  IF ~DpostFont.Slurp(path^, f.data, f.n) THEN RETURN FALSE END;
  IF f.kind # Otf THEN
    IF ~DpostFont.Slurp(afm^, f.afm, f.afmN) THEN f.data := NIL; RETURN FALSE END
  END;
  f.path := path;
  RETURN TRUE
END Try;

(* The URW font for the standard font of PostScript name name, read, or
   NIL if name isn't one of the 35 (or Varitimes) or isn't found *)
PROCEDURE Find*(name-: ARRAY OF CHAR): Found;
  VAR f: Found; t, d: INTEGER; new, old: S.String;
BEGIN
  t := 0;
  WHILE (t < nTable) & ~S.Equal(table[t].name, name) DO INC(t) END;
  IF t = nTable THEN RETURN NIL END;
  IF dirs = NIL THEN ReadDirs END;
  NEW(f); f.afm := NIL; f.afmN := 0; f.serif := table[t].serif;
  f.standIn := table[t].standIn;
  f.symbolic := S.Equal(name, "Symbol") OR S.Equal(name, "ZapfDingbats");
  new := S.New(table[t].new); old := S.New(table[t].old);
  f.kind := Otf; d := 0;
  WHILE (d < nDirs) & ~Try(dirs[d], new, ".otf", f) DO INC(d) END;
  IF d < nDirs THEN RETURN f END;
  f.kind := Pfa; d := 0;
  WHILE (d < nDirs) & ~Try(dirs[d], new, ".t1", f) DO INC(d) END;
  IF d < nDirs THEN RETURN f END;
  f.kind := Pfb; d := 0;
  WHILE (d < nDirs) & ~Try(dirs[d], old, ".pfb", f) DO INC(d) END;
  IF d < nDirs THEN RETURN f END;
  RETURN NIL
END Find;

BEGIN
  nTable := 0; dirs := NIL; nDirs := 0;
  Add("Times-Roman", "NimbusRoman-Regular", "n021003l", TRUE);
  Add("Times-Italic", "NimbusRoman-Italic", "n021023l", TRUE);
  Add("Times-Bold", "NimbusRoman-Bold", "n021004l", TRUE);
  Add("Times-BoldItalic", "NimbusRoman-BoldItalic", "n021024l", TRUE);
  Add("Helvetica", "NimbusSans-Regular", "n019003l", FALSE);
  Add("Helvetica-Oblique", "NimbusSans-Italic", "n019023l", FALSE);
  Add("Helvetica-Bold", "NimbusSans-Bold", "n019004l", FALSE);
  Add("Helvetica-BoldOblique", "NimbusSans-BoldItalic", "n019024l", FALSE);
  Add("Helvetica-Narrow", "NimbusSansNarrow-Regular", "n019043l", FALSE);
  Add("Helvetica-Narrow-Oblique", "NimbusSansNarrow-Oblique", "n019063l", FALSE);
  Add("Helvetica-Narrow-Bold", "NimbusSansNarrow-Bold", "n019044l", FALSE);
  Add("Helvetica-Narrow-BoldOblique", "NimbusSansNarrow-BoldOblique", "n019064l", FALSE);
  Add("Courier", "NimbusMonoPS-Regular", "n022003l", TRUE);
  Add("Courier-Oblique", "NimbusMonoPS-Italic", "n022023l", TRUE);
  Add("Courier-Bold", "NimbusMonoPS-Bold", "n022004l", TRUE);
  Add("Courier-BoldOblique", "NimbusMonoPS-BoldItalic", "n022024l", TRUE);
  Add("AvantGarde-Book", "URWGothic-Book", "a010013l", FALSE);
  Add("AvantGarde-BookOblique", "URWGothic-BookOblique", "a010033l", FALSE);
  Add("AvantGarde-Demi", "URWGothic-Demi", "a010015l", FALSE);
  Add("AvantGarde-DemiOblique", "URWGothic-DemiOblique", "a010035l", FALSE);
  Add("Bookman-Light", "URWBookman-Light", "b018012l", TRUE);
  Add("Bookman-LightItalic", "URWBookman-LightItalic", "b018032l", TRUE);
  Add("Bookman-Demi", "URWBookman-Demi", "b018015l", TRUE);
  Add("Bookman-DemiItalic", "URWBookman-DemiItalic", "b018035l", TRUE);
  Add("NewCenturySchlbk-Roman", "C059-Roman", "c059013l", TRUE);
  Add("NewCenturySchlbk-Italic", "C059-Italic", "c059033l", TRUE);
  Add("NewCenturySchlbk-Bold", "C059-Bold", "c059016l", TRUE);
  Add("NewCenturySchlbk-BoldItalic", "C059-BdIta", "c059036l", TRUE);
  Add("Palatino-Roman", "P052-Roman", "p052003l", TRUE);
  Add("Palatino-Italic", "P052-Italic", "p052023l", TRUE);
  Add("Palatino-Bold", "P052-Bold", "p052004l", TRUE);
  Add("Palatino-BoldItalic", "P052-BoldItalic", "p052024l", TRUE);
  Add("ZapfChancery-MediumItalic", "Z003-MediumItalic", "z003034l", FALSE);
  Add("Symbol", "StandardSymbolsPS", "s050000l", FALSE);
  Add("ZapfDingbats", "D050000L", "d050000l", FALSE);
  AddStandIn("Varitimes#Roman", "NimbusRoman-Regular", "n021003l");
  AddStandIn("Varitimes#Italic", "NimbusRoman-Italic", "n021023l");
  AddStandIn("Varitimes#Bold", "NimbusRoman-Bold", "n021004l");
  AddStandIn("Varitimes#BoldItalic", "NimbusRoman-BoldItalic", "n021024l")
END DpdfUrw.
