import java.io.BufferedReader;
import java.io.FileInputStream;
import java.io.InputStreamReader;
import java.io.StringReader;
import java.nio.charset.StandardCharsets;
import java.util.BitSet;
import java.util.Locale;

import org.openscience.cdk.aromaticity.Kekulization;
import org.openscience.cdk.fingerprint.CircularFingerprinter;
import org.openscience.cdk.fingerprint.IBitFingerprint;
import org.openscience.cdk.fingerprint.MACCSFingerprinter;
import org.openscience.cdk.geometry.cip.CIPTool;
import org.openscience.cdk.graph.Cycles;
import org.openscience.cdk.interfaces.IAtom;
import org.openscience.cdk.interfaces.IAtomContainer;
import org.openscience.cdk.interfaces.IBond;
import org.openscience.cdk.interfaces.IChemObjectBuilder;
import org.openscience.cdk.interfaces.IMolecularFormula;
import org.openscience.cdk.io.MDLV2000Reader;
import org.openscience.cdk.io.MDLV3000Reader;
import org.openscience.cdk.silent.SilentChemObjectBuilder;
import org.openscience.cdk.smarts.SmartsPattern;
import org.openscience.cdk.smiles.SmilesGenerator;
import org.openscience.cdk.smiles.SmilesParser;
import org.openscience.cdk.tools.CDKHydrogenAdder;
import org.openscience.cdk.tools.manipulator.AtomContainerManipulator;
import org.openscience.cdk.tools.manipulator.MolecularFormulaManipulator;

/**
 * Differential CDK 2.9 bridge for `bin/rune-external chemconf`.
 *
 * Supports `--self-test` and `--batch <tsv-file>` with line commands:
 *   SMILES\t<id>\t<smiles>
 *   SMARTS\t<id>\t<smarts>\t<smiles>
 *   TANIMOTO\t<id>\t<smi1>\t<smi2>
 *   MOL\t<id>\t<path>
 */
public final class CdkBridge {
    private CdkBridge() {}

    private static String readUtf8(String path) throws Exception {
        StringBuilder sb = new StringBuilder();
        try (BufferedReader br = new BufferedReader(
                new InputStreamReader(new FileInputStream(path), StandardCharsets.UTF_8))) {
            char[] buf = new char[4096];
            int n;
            while ((n = br.read(buf)) >= 0) {
                sb.append(buf, 0, n);
            }
        }
        return sb.toString();
    }

    private static String bitSetCsv(BitSet bs) {
        StringBuilder sb = new StringBuilder();
        boolean first = true;
        for (int b = bs.nextSetBit(0); b >= 0; b = bs.nextSetBit(b + 1)) {
            if (!first) sb.append(',');
            first = false;
            sb.append(b);
        }
        return sb.toString();
    }

    private static double tanimoto(BitSet a, BitSet b) {
        BitSet inter = (BitSet) a.clone();
        inter.and(b);
        BitSet uni = (BitSet) a.clone();
        uni.or(b);
        int u = uni.cardinality();
        if (u == 0) return 1.0;
        return ((double) inter.cardinality()) / ((double) u);
    }

    private static void prepareMol(IAtomContainer mol) throws Exception {
        boolean needsKek = false;
        for (IBond b : mol.bonds()) {
            if (b.getOrder() == IBond.Order.UNSET) {
                needsKek = true;
                break;
            }
        }
        AtomContainerManipulator.percieveAtomTypesAndConfigureAtoms(mol);
        if (needsKek) {
            Kekulization.kekulize(mol);
            AtomContainerManipulator.percieveAtomTypesAndConfigureAtoms(mol);
        }
        CDKHydrogenAdder.getInstance(mol.getBuilder()).addImplicitHydrogens(mol);
    }

    private static String handleSmiles(
            IChemObjectBuilder builder,
            SmilesParser sp,
            SmilesGenerator sg,
            MACCSFingerprinter maccs,
            CircularFingerprinter ecfp4,
            String id,
            String smi) throws Exception {
        IAtomContainer mol = sp.parseSmiles(smi);
        prepareMol(mol);
        int nAtoms = mol.getAtomCount();
        int nBonds = mol.getBondCount();

        IMolecularFormula mf = MolecularFormulaManipulator.getMolecularFormula(mol);
        String hill = MolecularFormulaManipulator.getHillString(mf);
        double monoMass = MolecularFormulaManipulator.getMass(mf, MolecularFormulaManipulator.MonoIsotopic);

        int mcbCycles = Cycles.mcb(mol).numberOfCycles();
        int relCycles = Cycles.relevant(mol).numberOfCycles();

        CIPTool.label(mol);
        StringBuilder atomCips = new StringBuilder();
        for (int i = 0; i < nAtoms; i++) {
            IAtom a = mol.getAtom(i);
            Object lbl = a.getProperty("cip.label");
            if (lbl != null && !"NONE".equals(lbl.toString())) {
                if (atomCips.length() > 0) atomCips.append(',');
                atomCips.append(i).append(':').append(lbl);
            }
        }
        StringBuilder bondCips = new StringBuilder();
        for (int i = 0; i < nBonds; i++) {
            IBond b = mol.getBond(i);
            Object lbl = b.getProperty("cip.label");
            if (lbl != null && !"NONE".equals(lbl.toString())) {
                if (bondCips.length() > 0) bondCips.append(',');
                bondCips.append(i).append(':').append(lbl);
            }
        }

        String canSmi = sg.create(mol);

        IBitFingerprint maccsFp = maccs.getBitFingerprint(mol);
        IBitFingerprint ecfpFp = ecfp4.getBitFingerprint(mol);

        return String.format(Locale.ROOT,
                "OK\t%s\t%d\t%d\t%s\t%.8f\t%d\t%d\t%s\t%s\t%s\t%s\t%s",
                id, nAtoms, nBonds, hill, monoMass, mcbCycles, relCycles,
                canSmi, atomCips, bondCips,
                bitSetCsv(maccsFp.asBitSet()),
                bitSetCsv(ecfpFp.asBitSet()));
    }

    private static String handleSmarts(
            IChemObjectBuilder builder,
            SmilesParser sp,
            String id,
            String smarts,
            String smi) throws Exception {
        IAtomContainer mol = sp.parseSmiles(smi);
        prepareMol(mol);
        SmartsPattern.prepare(mol);
        SmartsPattern pat = SmartsPattern.create(smarts, builder);
        int allCnt = pat.matchAll(mol).count();
        int uniqCnt = pat.matchAll(mol).uniqueAtoms().count();
        return String.format(Locale.ROOT, "OK\t%s\t%d\t%d", id, allCnt, uniqCnt);
    }

    private static String handleTanimoto(
            SmilesParser sp,
            MACCSFingerprinter maccs,
            CircularFingerprinter ecfp4,
            String id,
            String smi1,
            String smi2) throws Exception {
        IAtomContainer m1 = sp.parseSmiles(smi1);
        IAtomContainer m2 = sp.parseSmiles(smi2);
        prepareMol(m1);
        prepareMol(m2);
        double tMaccs = tanimoto(maccs.getBitFingerprint(m1).asBitSet(),
                                 maccs.getBitFingerprint(m2).asBitSet());
        double tEcfp4 = tanimoto(ecfp4.getBitFingerprint(m1).asBitSet(),
                                 ecfp4.getBitFingerprint(m2).asBitSet());
        return String.format(Locale.ROOT, "OK\t%s\t%.8f\t%.8f", id, tMaccs, tEcfp4);
    }

    private static String handleMolFile(
            IChemObjectBuilder builder,
            SmilesGenerator sg,
            String id,
            String path) throws Exception {
        String text = readUtf8(path);
        IAtomContainer mol;
        if (text.contains("V3000")) {
            try (MDLV3000Reader r = new MDLV3000Reader(new StringReader(text))) {
                mol = r.read(builder.newInstance(IAtomContainer.class));
            }
        } else {
            try (MDLV2000Reader r = new MDLV2000Reader(new StringReader(text))) {
                mol = r.read(builder.newInstance(IAtomContainer.class));
            }
        }
        prepareMol(mol);
        IMolecularFormula mf = MolecularFormulaManipulator.getMolecularFormula(mol);
        String hill = MolecularFormulaManipulator.getHillString(mf);
        double monoMass = MolecularFormulaManipulator.getMass(mf, MolecularFormulaManipulator.MonoIsotopic);
        String canSmi = sg.create(mol);
        return String.format(Locale.ROOT, "OK\t%s\t%d\t%d\t%s\t%.8f\t%s",
                id, mol.getAtomCount(), mol.getBondCount(), hill, monoMass, canSmi);
    }

    public static void main(String[] args) throws Exception {
        boolean selfTest = false;
        String batchPath = null;

        for (int i = 0; i < args.length; i++) {
            String a = args[i];
            if ("--self-test".equals(a)) {
                selfTest = true;
            } else if ("--batch".equals(a) && i + 1 < args.length) {
                batchPath = args[++i];
            } else {
                System.err.println("Unknown argument: " + a);
                System.exit(2);
            }
        }

        if (selfTest) {
            IChemObjectBuilder builder = SilentChemObjectBuilder.getInstance();
            SmilesParser sp = new SmilesParser(builder);
            IAtomContainer mol = sp.parseSmiles("CCO");
            if (mol.getAtomCount() != 3) {
                System.err.println("Self-test failed: expected 3 atoms");
                System.exit(1);
            }
            System.out.println("SELF_TEST_OK");
            return;
        }

        if (batchPath == null) {
            System.err.println("Usage: CdkBridge --self-test | --batch <file.tsv>");
            System.exit(2);
        }

        IChemObjectBuilder builder = SilentChemObjectBuilder.getInstance();
        SmilesParser sp = new SmilesParser(builder);
        SmilesGenerator sg = SmilesGenerator.isomeric();
        MACCSFingerprinter maccs = new MACCSFingerprinter(builder);
        CircularFingerprinter ecfp4 = new CircularFingerprinter(CircularFingerprinter.CLASS_ECFP4, 2048);

        try (BufferedReader br = new BufferedReader(
                new InputStreamReader(new FileInputStream(batchPath), StandardCharsets.UTF_8))) {
            String line;
            while ((line = br.readLine()) != null) {
                if (line.isEmpty() || line.startsWith("#")) continue;
                String[] parts = line.split("\t", -1);
                String cmd = parts[0];
                String id = parts.length > 1 ? parts[1] : "";
                try {
                    if ("SMILES".equals(cmd) && parts.length >= 3) {
                        System.out.println(handleSmiles(builder, sp, sg, maccs, ecfp4, id, parts[2]));
                    } else if ("SMARTS".equals(cmd) && parts.length >= 4) {
                        System.out.println(handleSmarts(builder, sp, id, parts[2], parts[3]));
                    } else if ("TANIMOTO".equals(cmd) && parts.length >= 4) {
                        System.out.println(handleTanimoto(sp, maccs, ecfp4, id, parts[2], parts[3]));
                    } else if ("MOL".equals(cmd) && parts.length >= 3) {
                        System.out.println(handleMolFile(builder, sg, id, parts[2]));
                    } else {
                        System.out.println("ERR\t" + id + "\tinvalid command");
                    }
                } catch (Exception ex) {
                    String msg = ex.getMessage() == null ? ex.getClass().getName() : ex.getMessage();
                    System.out.println("ERR\t" + id + "\t" + msg.replace('\t', ' ').replace('\n', ' '));
                }
            }
        }
    }
}
