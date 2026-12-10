MODULE TroffHyphTest;
(* Tests of troff's classic hyphenation, TroffHyph: hyphen and its
   exception words (.hw), suffix table and digram tables, through
   movword, with .hy's modes, .nh, .ht, .hlm and .hlc, .shc, .hylen, .hc
   and \%, .lpfx, .hcode (letters, a digit given a letter's code, and
   words with motions in them), and their registers.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-09), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's, with the reference's program name made
   "troff", apart from h.tr, which is poroff's, checked by hand. There
   the C goes wrong in three ways (decision 11):

   - .lpfx "quoted. caselpfx (n5.c) skips the argument's opening
     quote by going on to the prefix's next entry, which leaves its
     first entry unset, so the reference sets whatever was there
     before each prefix, and .tm shows it; in longer documents it put
     out wild motions or crashed. poroff leaves the quote out: the
     prefix is "quoted".
   - .hcode 0a, then a word with 0 in it to hyphenate. suffix folds
     the word's last letter, 0 taken for a letter by its code, as if
     it were upper case, and reads suftab[-17]; the reference crashes
     (n8.c:377). poroff finds no suffix for a code outside a to z,
     and the digrams break the word as "Under0stand-ing".
   - .hcode a\(:a. maplow gives a the code tr2un makes of the code
     tr2un made of a-umlaut's (n8.c:424-425), which is no letter from
     a to z, and dilook then reads outside its tables with it
     (n8.c:519): the reference broke "ac-commodating" by what it found
     there. poroff's dilook gives 0 for a code outside a to z, and the
     paragraph is not hyphenated. Until \( is read (setch, Phase 7.7),
     poroff's getch gives "(" for it, so a's code here is "(", also
     outside a to z.

   The documents' words avoid the ligatures (fi, fl, ff), which are
   Phase 7.7's. .pl and the traps are Phase 7.6's, so e.tr and g.tr
   run on at the default page length, a page ending when a line's
   baseline is past its foot, as it does without traps. b.tr is a.tr with ".do xflag 3" first,
   and g.tr is 80 lines of words taken at random from a dictionary,
   the first 40 at .ll 1.7i, the others at .ll 3.1i, with no
   ligatures in them. With P the line
   "Understanding abbreviations demonstrates particularly accommodating
   behaviour, understanding abbreviations demonstrates particularly
   accommodating behaviour." ("%22" in Add a double quote):

     a.tr:
     .ll 2i
     The international organization of hyphenation requires considerable
     understanding about computational linguistics and typographical
     conventions, especially when encountering extraordinarily lengthy words.
     .br
     .tm hy=\n[.hy] hlm=\n[.hlm] hlc=\n[.hlc] hylen=\n[.hylen] shc=\n[.shc] lpfx=\n[.lpfx]
     .hw ty-pog-ra-phy com-pu-ta-tion-al
     .ll 1.5i
     Computational typography: typographical computational typography typographys.
     .br
     .hy 14
     Understanding abbreviations demonstrates particularly accommodating
     behaviour.
     .br
     .nh
     .tm hy=\n[.hy]
     Understanding abbreviations demonstrates particularly accommodating
     .br
     .hy
     .ht 50
     .tm ht
     Understanding abbreviations demonstrates particularly accommodating
     .br
     .ht
     .hlm 1
     .tm hlm=\n[.hlm]
     Understanding abbreviations demonstrates particularly accommodating
     behaviour understanding abbreviations demonstrates particularly
     accommodating behaviour.
     .br
     .hlm
     .shc +
     Understanding abbreviations demonstrates particularly accommodating
     .br
     .tm shc=\n[.shc]
     .shc
     .hylen 12
     .tm hylen=\n[.hylen]
     Understanding abbreviations demonstrates particularly accommodating
     .br
     .hylen
     .hc ^
     Under^standing ab^breviations demon^strates par^ticularly accommodating
     .br
     .hc
     Under\%standing ab\%breviations demon\%strates par\%ticularly
     .br
     .lpfx >>
     Understanding abbreviations demonstrates particularly accommodating
     .br
     .tm lpfx=\n[.lpfx]
     .lpfx
     .hcode aA eE
     .tm hcode
     Understanding abbreviations demonstrates particularly accommodating
     .br

     c.tr:
     .do xflag 3
     .ll 1i
     .hw -
     .hw ex-am-ple
     Example examples example.
     .br
     .hw al-pha-bet-i-cal
     Alphabetical alphabeticals.
     .br
     Understanding abbreviations
     .br
     .hw
     .hw    re-ally   tre-men-dous  
     Really tremendous tremendously really.
     .br

     d.tr:
     .do xflag 3
     .ll 1i
     .hcode aa ee
     .ll 0.8i
     Ab\h'70u'breviations under\h'80u'standing demon\h'66u'strates par\h'90u'ticular
     .br
     .hcode aa ee
     .ll 1i
     .hcode 0a
     Under0standing abbrevi0tions dem0nstrates
     .br
     .hcode 00
     .ll 2.5i
     Some words to pad the line before under\h'70u'standing
     .br
     Some words to pad the line before under\h'2u'standing
     .br
     Some words to pad the line before understanding
     .br
     Some words to pad the line before under\h'10p'standing
     .br

     e.tr:
     .do xflag 3
     .ll 1.3i
     .hy 0
     .tm hy=\n[.hy]
     P
     .br
     .hy 1
     .tm hy=\n[.hy]
     P
     .br
     .hy 2
     .tm hy=\n[.hy]
     P
     .br
     .hy 4
     .tm hy=\n[.hy]
     P
     .br
     .hy 8
     .tm hy=\n[.hy]
     P
     .br
     .hy 16
     .tm hy=\n[.hy]
     P
     .br
     .hy 32
     .tm hy=\n[.hy]
     P
     .br
     .hy 48
     .tm hy=\n[.hy]
     P
     .br
     .hy 12
     .tm hy=\n[.hy]
     P
     .br
     .hy 14
     .tm hy=\n[.hy]
     P
     .br
     .hy 60
     .tm hy=\n[.hy]
     P
     .br
     .hy
     .ht -5
     P
     .br
     .ht 0
     P
     .br
     .ht 1000
     P
     .br
     .ht

     f.tr:
     .do xflag 3
     .ll 1.3i
     .hw TYPO-GRAPHY Re-Mark-able
     Typography TYPOGRAPHY typographys remarkable Remarkables remarkably.
     .br
     .br
     .hylen 0
     .ll 0.5i
     On an ox at it, by me.
     .br
     .hylen -3
     Aa Ab abc.
     .br
     .hlm 0
     .tm hlm=\n[.hlm]
     P
     .br
     .hlm 2
     .tm hlc=\n[.hlc]
     P
     .tm hlc=\n[.hlc]
     .br

     h.tr:
     .do xflag 3
     .ll 1.5i
     .lpfx "quoted
     .tm lpfx=\n[.lpfx]
     Understanding abbreviations demonstrates particularly accommodating behaviour.
     .br
     .lpfx
     .ll 0.8i
     .hcode 0a
     Under0standing
     .br
     .hcode 00
     .ll 1i
     .hcode a\(:a
     Understanding abbreviations demonstrates particularly accommodating
     .br

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph;

CONST
  Scenarios = 8;
  Max = 16384;  (* a document's bytes *)
  FontDir = "../lib/poroff/doctools/font";  (* from build/test *)

VAR
  buf: ARRAY Max OF CHAR;  (* the document being made *)
  len: INTEGER;

PROCEDURE Begin;
BEGIN
  len := 0
END Begin;

(* Adds s to the document with no newline after it: %XX a byte *)
PROCEDURE Add0(s: ARRAY OF CHAR);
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
      buf[len] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2)
    ELSE buf[len] := s[k]
    END;
    INC(len); INC(k)
  END
END Add0;

(* Adds a line to the document *)
PROCEDURE Add(s: ARRAY OF CHAR);
BEGIN
  Add0(s); buf[len] := 0AX; INC(len)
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

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  s[0] := CHR(ORD("a") + k - 1); s[1] := "."; s[2] := "t"; s[3] := "r";
  s[4] := 0X
END File;

(* A child: troff over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  IF ~W.Init(RoffStrings.New(FontDir), "ps") THEN RoffDiag.Exit(1) END;
  O.Init; L.Init; Fi.Init; Tb.Init; Hy.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents, written to the working directory *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".ll 2i");
  Add0("The international organization of hyphenation requires ");
  Add("considerable");
  Add("understanding about computational linguistics and typographical");
  Add0("conventions, especially when encountering extraordinarily lengthy ");
  Add("words.");
  Add(".br");
  Add0(".tm hy=\n[.hy] hlm=\n[.hlm] hlc=\n[.hlc] hylen=\n[.hylen] ");
  Add("shc=\n[.shc] lpfx=\n[.lpfx]");
  Add(".hw ty-pog-ra-phy com-pu-ta-tion-al");
  Add(".ll 1.5i");
  Add0("Computational typography: typographical computational typography ");
  Add("typographys.");
  Add(".br");
  Add(".hy 14");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add("behaviour.");
  Add(".br");
  Add(".nh");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".hy");
  Add(".ht 50");
  Add(".tm ht");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".ht");
  Add(".hlm 1");
  Add(".tm hlm=\n[.hlm]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add("behaviour understanding abbreviations demonstrates particularly");
  Add("accommodating behaviour.");
  Add(".br");
  Add(".hlm");
  Add(".shc +");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".tm shc=\n[.shc]");
  Add(".shc");
  Add(".hylen 12");
  Add(".tm hylen=\n[.hylen]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".hylen");
  Add(".hc ^");
  Add0("Under^standing ab^breviations demon^strates par^ticularly ");
  Add("accommodating");
  Add(".br");
  Add(".hc");
  Add0("Under\%25standing ab\%25breviations demon\%25strates ");
  Add("par\%25ticularly");
  Add(".br");
  Add(".lpfx >>");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".tm lpfx=\n[.lpfx]");
  Add(".lpfx");
  Add(".hcode aA eE");
  Add(".tm hcode");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Save("a.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 2i");
  Add0("The international organization of hyphenation requires ");
  Add("considerable");
  Add("understanding about computational linguistics and typographical");
  Add0("conventions, especially when encountering extraordinarily lengthy ");
  Add("words.");
  Add(".br");
  Add0(".tm hy=\n[.hy] hlm=\n[.hlm] hlc=\n[.hlc] hylen=\n[.hylen] ");
  Add("shc=\n[.shc] lpfx=\n[.lpfx]");
  Add(".hw ty-pog-ra-phy com-pu-ta-tion-al");
  Add(".ll 1.5i");
  Add0("Computational typography: typographical computational typography ");
  Add("typographys.");
  Add(".br");
  Add(".hy 14");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add("behaviour.");
  Add(".br");
  Add(".nh");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".hy");
  Add(".ht 50");
  Add(".tm ht");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".ht");
  Add(".hlm 1");
  Add(".tm hlm=\n[.hlm]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add("behaviour understanding abbreviations demonstrates particularly");
  Add("accommodating behaviour.");
  Add(".br");
  Add(".hlm");
  Add(".shc +");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".tm shc=\n[.shc]");
  Add(".shc");
  Add(".hylen 12");
  Add(".tm hylen=\n[.hylen]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".hylen");
  Add(".hc ^");
  Add0("Under^standing ab^breviations demon^strates par^ticularly ");
  Add("accommodating");
  Add(".br");
  Add(".hc");
  Add0("Under\%25standing ab\%25breviations demon\%25strates ");
  Add("par\%25ticularly");
  Add(".br");
  Add(".lpfx >>");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Add(".tm lpfx=\n[.lpfx]");
  Add(".lpfx");
  Add(".hcode aA eE");
  Add(".tm hcode");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Save("b.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 1i");
  Add(".hw -");
  Add(".hw ex-am-ple");
  Add("Example examples example.");
  Add(".br");
  Add(".hw al-pha-bet-i-cal");
  Add("Alphabetical alphabeticals.");
  Add(".br");
  Add("Understanding abbreviations");
  Add(".br");
  Add(".hw");
  Add(".hw    re-ally   tre-men-dous  ");
  Add("Really tremendous tremendously really.");
  Add(".br");
  Save("c.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 1i");
  Add(".hcode aa ee");
  Add(".ll 0.8i");
  Add0("Ab\h'70u'breviations under\h'80u'standing demon\h'66u'strates ");
  Add("par\h'90u'ticular");
  Add(".br");
  Add(".hcode aa ee");
  Add(".ll 1i");
  Add(".hcode 0a");
  Add("Under0standing abbrevi0tions dem0nstrates");
  Add(".br");
  Add(".hcode 00");
  Add(".ll 2.5i");
  Add("Some words to pad the line before under\h'70u'standing");
  Add(".br");
  Add("Some words to pad the line before under\h'2u'standing");
  Add(".br");
  Add("Some words to pad the line before understanding");
  Add(".br");
  Add("Some words to pad the line before under\h'10p'standing");
  Add(".br");
  Save("d.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 1.3i");
  Add(".hy 0");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 1");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 2");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 4");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 8");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 16");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 32");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 48");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 12");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 14");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy 60");
  Add(".tm hy=\n[.hy]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hy");
  Add(".ht -5");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".ht 0");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".ht 1000");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".ht");
  Save("e.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 1.3i");
  Add(".hw TYPO-GRAPHY Re-Mark-able");
  Add0("Typography TYPOGRAPHY typographys remarkable Remarkables ");
  Add("remarkably.");
  Add(".br");
  Add(".br");
  Add(".hylen 0");
  Add(".ll 0.5i");
  Add("On an ox at it, by me.");
  Add(".br");
  Add(".hylen -3");
  Add("Aa Ab abc.");
  Add(".br");
  Add(".hlm 0");
  Add(".tm hlm=\n[.hlm]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".br");
  Add(".hlm 2");
  Add(".tm hlc=\n[.hlc]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add0("accommodating behaviour, understanding abbreviations demonstrates ");
  Add("particularly accommodating behaviour.");
  Add(".tm hlc=\n[.hlc]");
  Add(".br");
  Save("f.tr");

  Begin;
  Add(".ll 1.7i");
  Add0("Hump draught advertizer Beaumont Themistocles undiverseness ");
  Add("plasmid microchemically unadvancement Ayala");
  Add0("placableness jubilus intreats guruships soldanelle parapphyllia ");
  Add("bridemaiden alanyl Middlesbrough Valida");
  Add0("outtrades clubbed subsume GFCI foregathered diaspore Ragan Lavater ");
  Add("aphorizer cun");
  Add0("topicality lesed regrade rowelling acetylhydrazine Kirsti ");
  Add("plataleine nondeistic piliform berrigan");
  Add0("Chengtu Kleber tu feston imprimitivity wedding trionychoid Louvale ");
  Add("reintervene unshadily");
  Add0("barbituric hede carity underroof parroquet nondissipatedly ");
  Add("physiographic Anahola postmortems prehensor");
  Add0("coarsened altigraph femora brandywine epicolic sereno despect ");
  Add("dacron camp hypergalactia");
  Add0("fortunes Purgatorio anodally allseed burkite tintype uniface ");
  Add("dissentions gassier alicyclic");
  Add0("saker snarls reissued oilmonger plymouth faceharden torchweed ");
  Add("nonclass camphocarboxylic Karia");
  Add0("buccobranchial tushie denize artiodactyl Gongorist chirp olio ");
  Add("pardalote reversed pemican");
  Add0("uteri gruntles Castalides childward Chibcha metallochromy coheir ");
  Add("pretranscription rodney erythrism");
  Add0("erotology continuativeness sundriesman Reeder OCO unpreclusive ");
  Add("matriculator currack alleged sloyd");
  Add0("making thiamins monomaniacs rusticness sarcinas polycarpic ");
  Add("apartments massiveness aurora warring");
  Add0("Laminaria irrotationally Meissonier faradize intraprostatic ");
  Add("tumbled negligences rancidity imposter meharis");
  Add0("quintuple autostyly indisposed pirates consumables tainos kersmash ");
  Add("forewish moorpunky subhooked");
  Add0("skraeling Afro lanner cartilaginous postscapula diethylmalonylurea ");
  Add("Belview indetermined narratio doughhead");
  Add0("peristylium superaccessory Aluino equalises Columbid monoplasmatic ");
  Add("Maulana wariment nonsequaciousness slamp");
  Add0("Aspatia arborization antiphilosophically sorrier sexillion ");
  Add("gerontologic syringotomy shelfpiece goodwill signers");
  Add0("Price antwerp shabbat calcaneotibial Foscalina chickenheartedness ");
  Add("platymesaticephalic Aguila NATO exteriorized");
  Add0("aquatone hardenability ceasing horrorize Juarez splitted Cyrenian ");
  Add("chelonid baning roud");
  Add0("phytosociology givin Booth ontosophy rippling precancellation ");
  Add("convictions nighted chob photogrammetry");
  Add0("cleech hemelyttra methanol reliquary harrage gospelist Felty ");
  Add("unfortunately Braeunig unisexuality");
  Add0("pronpl haplontic nonspontaneous scraper thomite recompenser ");
  Add("enterocoelic squinnies Maddalena downcry");
  Add0("protobranchiate Trigonia laundrymaid obscurely protagonism ");
  Add("homoplasy sectionalization overbragged orchidean hydrotheca");
  Add0("antedate fearless intersections enterobiliary dimwitted phrenology ");
  Add("Promethean lumpers revelatory Matias");
  Add0("afterswell Kenesaw cuarteron facsim incuse pyloralgia indus ");
  Add("Paphiopedilum globulariaceous halacha");
  Add0("eminencies herbarizing backouts vivisectionists ambaris ");
  Add("crepusculum pseudolalia bedriddenness scapular juggled");
  Add0("nightfall stract Baroja pioneered Mahayanist niggerling khatib ");
  Add("unfeeing valerates caryatidal");
  Add0("plectrums epitrochoid synechiae unicostate counterlath mitzvah IPC ");
  Add("Sumatran kelping commencement");
  Add0("Swietenia dray semiorthodox scrolls gravitas pistic bulled ");
  Add("unifoliate unmonarchically uranometry");
  Add0("outperforms Gladsheim wingover Sipple trenchful skidway totalizer ");
  Add("chyometer misadvisedly canceled");
  Add0("acetable militiaman vellicating pruniferous reveree champain ");
  Add("pawmark maximizing redetermine coprophagan");
  Add0("moguls wikiup grubbery shaders schleps catecheses lollup ");
  Add("nonpunitive theophrastaceous Novosibirsk");
  Add0("harmoniser unauthenticalness kendo helluo kephir mancipee ");
  Add("polygynious purgatives rubefacience Lyford");
  Add0("sporadism inburnt actinotherapeutic woodagate unphotographic ");
  Add("pedipulate loreal noncerebral Hippoglossus devotement");
  Add0("prefects honeyfugle conjointness negress rehone lithochromatics ");
  Add("rescissions evades brags instructively");
  Add0("incumbrancer Schwarzian Federal inertial DTAS Mulloy aerobically ");
  Add("anagnostes assertorial furbisher");
  Add0("rapeoil Pattin hiortdahlite preenlightenment vortical hyperphagic ");
  Add("premisrepresent serves nerine pirogue");
  Add0("Pipra uncongregative techiest Mylander malignity Okuari knows ");
  Add("archdefender routemarch Sydneyite");
  Add0("Kashube nonrestrictedly aegises Sylvester beknave pollocks Etamin ");
  Add("cachets Middlesex lilyhanded");
  Add(".br");
  Add(".ll 3.1i");
  Add0("pencilry melanger spotlike quiver refragability countercommand ");
  Add("Dilaudid monotypic paella melodist");
  Add0("Nihhi vermifugal shipbuild rheumed jargonising thanked postexist ");
  Add("unpractice Bronwood Datism");
  Add0("lakers imbalm lauding bilbie hydrula phthises degenerated ");
  Add("catakinetic stintless hepatectomize");
  Add0("testily jarosite Phegeus monorchis sitars coyoting poggies Haymes ");
  Add("photogeologic earhole");
  Add0("peritrematous DIL minivacation desperados bandspreading Sinicizing ");
  Add("raphael sargasso carbure kercher");
  Add0("recoaled siwashing smyrniote unassorted arghan thaumaturgus Mimpei ");
  Add("aerocartography woolmen academie");
  Add0("howling Trilley tetrasyllable Pteropidae accrued hooknose mayapis ");
  Add("caban revisualizing alantolic");
  Add0("sulphurlike annabergite dividableness defenselessness pawk ");
  Add("vicegeral puberty readept gestations Spiros");
  Add0("potstick picklelike condolent regarnish dollface Milon sangamon ");
  Add("chiasmatype connoissance cradlefellow");
  Add0("pizzicato upwhelm philatelies carburettor animation Caitlin ");
  Add("biogenesist dastur plunderable pannag");
  Add0("ophthalmodiastimeter sedarim myriotheist baronries squeaklet ");
  Add("Aggadoth Taylors viomycins renneting incomeless");
  Add0("condylura Tulle fabric keypunches granage dandiest antidemocracy ");
  Add("Gian silicotic Cades");
  Add0("resignedness bashment justiciar disconsonancy nonlucrativeness ");
  Add("Shevat machiavel Allvar avoy engreaten");
  Add0("masts resonated Vargas arrage niddering avoids Seshat Fabrice ");
  Add("forfeit Eoanthropus");
  Add0("Arras cripples Rhadamanthus decipherable iatromechanical acrogamy ");
  Add("nonuniquely homophony moldy Saprolegniaceae");
  Add0("Frankenia Pascoe begary feign syncarpous malmarsh Swaziland Tynan ");
  Add("retreaded Entada");
  Add0("miscarries hyalomelan meacon triskele overwiped ameliorated ");
  Add("yockernut feltmonger brachydomal decimalisation");
  Add0("Darbie komondorock lofts dichasial addita hearses masurium ");
  Add("quotability Lamba cephalometric");
  Add0("intranuclear preboiled mach invariantly mercers Staines beardy ");
  Add("chivaree mopish katalase");
  Add0("Puklich fettling magisteriality discerping opaquest Hadas jennies ");
  Add("extramodal negligee antis");
  Add0("grouter subpanation anachromasis Izzy Coviello Fauve trampling ");
  Add("Cladophorales brouhahas ditt");
  Add0("Glimp proetid Woodville Cimbrian puntabout nonaspersion opelu ");
  Add("Zervanite fantail crimsony");
  Add0("leader kenyte empaled unappositely messing liters simlin ");
  Add("reproductive earthmoving Heteromera");
  Add0("outshow peritonaeum dubbings Erund nonregistrability Swertia ");
  Add("clavicle transfuses Garlan Rugby");
  Add0("Nils rhinogenous leafbird preconcernment foamers mesaticephaly ");
  Add("sciatically phlebitis electrocontractility Christiana");
  Add0("unscreened Chippeways synkatathesis phylogenetical brochettes ");
  Add("primely glottalization unforward vitochemical vatful");
  Add0("Lyncid anhemitonic stourly tychism reappraiser conjunctiveness ");
  Add("hygrometry Akhmatova malpracticing trilogist");
  Add0("bougie thistled Delphinapterus want Eurygaea improduction Dilley ");
  Add("suberization carterly behoves");
  Add0("RACEP lachrymosely pellagric upgrade heterocercy disgustfully ");
  Add("bebouldered typhoon hypapophysial Brahear");
  Add0("ergatocracy Hartsville chronaxia turner meature gymnanthous ");
  Add("kiotome mercurizing Olenidae wains");
  Add0("sigill siliciferous clinochlore gratuitous delayful Annamaria ");
  Add("latvians Tadousac sublieutenant Teutonophobe");
  Add0("Kathye minutial Anacardium stridulating toughies tires octyne ");
  Add("forehill Meggie Keensburg");
  Add0("sillandar buttocks describes hectography Cerberic gluttingly ");
  Add("scolecid unepigrammatically endovaccination troglodytic");
  Add0("synclastic archabomination mesomorphism arapunga scissure ");
  Add("crystallometry Myrmeleontidae doggrels unvolcanically Homeworth");
  Add0("cowquake lorettoite unhued Apus psychograph hylomorphism simoon ");
  Add("socials deozonize randomnesses");
  Add0("Escalante recompensable pawnages turmoiled pleasurelessly frowsted ");
  Add("neckless superexpressive tawsing rehanged");
  Add0("juvenile ABFM cattlehide vanned warehouse sticktight handcart ");
  Add("aristomonarchy retromingently schmaltz");
  Add0("throughput assemblers ferruminating Tamara catenative ");
  Add("apocentricity yaply immaterial edginess washdish");
  Add0("jingoistic unreworded Boumdienne mobed thistlish unneutralising ");
  Add("Marionville unpurely semideity enqueues");
  Add0("guls pomaceous Bretwaldaship juvenescence motheriness ");
  Add("nonactualities isotac thannadar peregrinism unicolorate");
  Add(".br");
  Save("g.tr");

  Begin;
  Add(".do xflag 3");
  Add(".ll 1.5i");
  Add(".lpfx %22quoted");
  Add(".tm lpfx=\n[.lpfx]");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating behaviour.");
  Add(".br");
  Add(".lpfx");
  Add(".ll 0.8i");
  Add(".hcode 0a");
  Add("Under0standing");
  Add(".br");
  Add(".hcode 00");
  Add(".ll 1i");
  Add(".hcode a\(:a");
  Add0("Understanding abbreviations demonstrates particularly ");
  Add("accommodating");
  Add(".br");
  Save("h.tr");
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
END TroffHyphTest.
