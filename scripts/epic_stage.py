#!/usr/bin/env python3
"""epic-helper stage runner.

scripts/epic-run feeds this file on stdin to `python3 -` INSIDE the ePIC
container, so it sees the detector environment directly and needs no mount of
the plugin folder. It builds each tool's argv without a shell, runs it in the
run folder, and records every stage in <run-dir>/config.json (written when a
stage starts and again when it ends, so a killed run still leaves a record).
With --dry-run (host, no container) it prints the argv it would run.
"""
import argparse
import datetime
import json
import os
import random
import re
import subprocess
import sys
import time

MAX_EVENTS = 1000
SIM_OUT = "sim.edm4hep.root"
RECO_OUT = "reco.edm4eic.root"
HISTS_OUT = "hists.root"
# RootFile_service's default name; created only if a plugin asks for a histogram file. Passing
# -Phistsfile instead would make eicrecon exit on "unused parameter" when no plugin does.
HISTS_DEFAULT = "eicrecon.root"
# eicrecon parameters epic-run sets itself; --set may not change them.
RESERVED = {"plugins", "nthreads", "jana:nevents", "podio:output_file", "podio:output_collections",
            "podio:output_include_collections", "histsfile"}
GEN_OUT = "gen.hepmc"
GEN_STEER = "generator.cmnd"
SEED_MAX = 900_000_000  # Pythia 8's Random:seed maximum


def gen_margin(n):
    """Extra events to generate: runBeamShapeHepMC skips an event when Pythia gives up on it
    (seen once in 1000 at 10x100); npsim then takes the first n."""
    return 5 + n // 50
CROSSING_ANGLE = -0.025  # IP6, rad; negative in eicSimuBeamEffects' convention
# Beam momentum and vertex spreads for Pythia's BeamShape, per configuration and e x p beams,
# copied from eicSimuBeamEffects' steering files (github.com/bspage912/eicSimuBeamEffects,
# Pythia8/steerFiles, read 2026-12-17), which take them from the EIC CDR tables 3.3 and 3.4.
# Order: proton sigmapx, sigmapy, sigmapz; electron sigmapx, sigmapy, sigmapz; sigmaVertexX, sigmaVertexY (mm).
BEAM_SPREAD = {
    ("hiDiv", "18x275"): (0.000150, 0.000150, 0.00068, 0.000202, 0.000187, 0.00109, 0.084, 0.008),
    ("hiDiv", "10x275"): (0.000119, 0.000119, 0.00068, 0.000211, 0.000152, 0.00058, 0.067, 0.006),
    ("hiDiv", "10x100"): (0.000220, 0.000220, 0.00097, 0.000145, 0.000105, 0.00058, 0.098, 0.008),
    ("hiDiv", "5x100"): (0.000206, 0.000206, 0.00097, 0.000160, 0.000160, 0.00068, 0.088, 0.008),
    ("hiDiv", "5x41"): (0.000220, 0.000380, 0.00103, 0.000101, 0.000129, 0.00068, 0.140, 0.019),
    ("hiAcc", "18x275"): (0.000065, 0.000065, 0.00068, 0.000089, 0.000082, 0.00109, 0.192, 0.017),
    ("hiAcc", "10x275"): (0.000065, 0.000065, 0.00068, 0.000116, 0.000084, 0.00058, 0.122, 0.011),
    ("hiAcc", "10x100"): (0.000180, 0.000180, 0.00097, 0.000118, 0.000086, 0.00058, 0.120, 0.011),
    ("hiAcc", "5x100"): (0.000180, 0.000180, 0.00097, 0.000140, 0.000140, 0.00068, 0.101, 0.009),
    ("hiAcc", "5x41"): (0.000220, 0.000380, 0.00103, 0.000101, 0.000129, 0.00068, 0.140, 0.019),
}


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fail(msg):
    print(f"[epic-stage] error: {msg}", file=sys.stderr)
    sys.exit(1)


def image_line():
    try:
        lines = [l.strip() for l in open("/etc/jug_info") if "jug_" in l]
    except OSError:
        return ""
    return lines[-1].lstrip("- ").strip() if lines else ""


def config_path(run_dir):
    return os.path.join(run_dir, "config.json")


def load(run_dir):
    p = config_path(run_dir)
    if not os.path.exists(p):
        fail(f"no config.json in {run_dir}; is this a run folder made by 'epic-run simulate'?")
    with open(p) as f:
        return json.load(f)


def save(run_dir, cfg):
    p = config_path(run_dir)
    with open(p + ".tmp", "w") as f:
        json.dump(cfg, f, indent=2)
        f.write("\n")
    os.replace(p + ".tmp", p)


def pythia_steering(a):
    """Pythia 8 NC DIS steering for runBeamShapeHepMC (LO DIS settings as in eicSimuBeamEffects)."""
    e, p = a.beams.split("x")
    sp = BEAM_SPREAD[(a.beam_config, a.beams)]
    lines = [
        f"! epic-run: Pythia 8 NC DIS, {a.beams} GeV, {a.beam_config}",
        f"Main:numberOfEvents = {a.events + gen_margin(a.events)}",
        "Beams:frameType = 2", "Beams:idA = 2212", "Beams:idB = 11",
        f"Beams:eA = {p}", f"Beams:eB = {e}",
        "Beams:allowMomentumSpread = on",
        f"Beams:sigmapxA = {sp[0]}", f"Beams:sigmapyA = {sp[1]}", f"Beams:sigmapzA = {sp[2]}",
        f"Beams:sigmapxB = {sp[3]}", f"Beams:sigmapyB = {sp[4]}", f"Beams:sigmapzB = {sp[5]}",
        "Beams:allowVertexSpread = on",
        f"Beams:sigmaVertexX = {sp[6]}", f"Beams:sigmaVertexY = {sp[7]}", "Beams:sigmaVertexZ = 0.0",
        "PDF:pset = 2", "PDF:lepton = off",
        "WeakBosonExchange:ff2ff(t:gmZ) = on",
        "SpaceShower:dipoleRecoil = on", "SpaceShower:pTmaxMatch = 2",
        "TimeShower:QEDshowerByL = off",
        "PhaseSpace:mHatMin = 0.0", "PhaseSpace:pTHatMinDiverge = force 0.01",
        f"PhaseSpace:Q2Min = {a.q2_min}",
    ]
    if a.q2_max:
        lines.append(f"PhaseSpace:Q2Max = {a.q2_max}")
    lines += ["PartonLevel:MPI = off", "Next:numberCount = 0", "Next:numberShowEvent = 0",
              "Random:setSeed = on", f"Random:seed = {a.seed}"]
    return "\n".join(lines) + "\n"


def generate_argv(a):
    flag = {"hiDiv": "1", "hiAcc": "2"}[a.beam_config]
    e, p = a.beams.split("x")
    return ["runBeamShapeHepMC", GEN_STEER, flag, p, e, str(CROSSING_ANGLE), "generator.hist.root",
            GEN_OUT]


def count_entries(path):
    if path.endswith(".hepmc"):
        try:
            with open(path) as f:
                return sum(1 for line in f if line.startswith("E "))
        except OSError:
            return None
    try:
        import uproot
        return int(uproot.open(path)["events"].num_entries)
    except Exception as e:  # noqa: BLE001 - any read failure means "no usable output"
        print(f"[epic-stage] cannot read {path}: {e}", file=sys.stderr)
        return None


def run_stage(run_dir, cfg, name, argv, output, expect_entries, env, local=None, at_least=False):
    """Run one tool, stream its log to <name>.log, record the outcome. With at_least, the
    output may hold more than expect_entries events."""
    log = f"{name}.log"
    rec = {"name": name, "command": argv, "output": output, "log": log,
           "start_utc": now(), "status": "running"}
    if local:
        rec["local"] = local
    cfg["stages"].append(rec)
    save(run_dir, cfg)
    print(f"[epic-stage] {name}: running ({' '.join(argv[:1])}, log {log})", flush=True)
    t0 = time.time()
    n_err = 0
    with open(os.path.join(run_dir, log), "w") as f:
        p = subprocess.Popen(argv, cwd=run_dir, env=env, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, errors="replace")
        for line in p.stdout:
            f.write(line)
            if "[error]" in line or " ERROR " in line:
                n_err += 1
        rc = p.wait()
    entries = count_entries(os.path.join(run_dir, output)) if rc == 0 else None
    ok = rc == 0 and entries is not None and (
        entries >= expect_entries if at_least else entries == expect_entries)
    rec.update(end_utc=now(), wall_s=round(time.time() - t0, 1), exit_code=rc,
               entries=entries, error_lines=n_err, status="ok" if ok else "failed")
    save(run_dir, cfg)
    print(f"[epic-stage] {name}: {rec['status']} (exit {rc}, {entries} events, "
          f"{rec['wall_s']} s, {n_err} error lines in {log})", flush=True)
    if not ok:
        if rc == 0:
            print(f"[epic-stage] expected {'at least ' if at_least else ''}{expect_entries} events in {output}, found {entries}",
                  file=sys.stderr)
        with open(os.path.join(run_dir, log)) as f:
            tail = f.readlines()[-20:]
        sys.stderr.write("".join(tail))
    return ok


def npsim_argv(a, xml):
    argv = ["npsim", "--compactFile", xml, "-N", str(a.events),
            "--random.seed", str(a.seed), "--outputFile", SIM_OUT]
    if a.input:
        argv += ["--inputFiles", a.input]
        if a.skip:
            argv += ["--skipNEvents", str(a.skip)]
        return argv
    p_min, _, p_max = a.momentum.partition(":")
    argv += ["-G", "--gun.particle", a.gun, "--gun.multiplicity", str(a.multiplicity),
             "--gun.momentumMin", f"{float(p_min)}*GeV",
             "--gun.momentumMax", f"{float(p_max or p_min)}*GeV"]
    if a.eta:
        lo, hi = (float(v) for v in a.eta.split(":"))
        argv += ["--gun.etaMin", str(lo), "--gun.etaMax", str(hi), "--gun.distribution", "eta"]
    else:
        lo, hi = (float(v) for v in a.theta.split(":"))
        argv += ["--gun.thetaMin", f"{lo}*deg", "--gun.thetaMax", f"{hi}*deg",
                 "--gun.distribution", "cos(theta)"]
    if a.phi:
        lo, hi = (float(v) for v in a.phi.split(":"))
        argv += ["--gun.phiMin", f"{lo}*deg", "--gun.phiMax", f"{hi}*deg"]
    return argv


def dev_options(a):
    """eicrecon -P options for user plugins (--plugins), parameters (--set), kept collections (--keep)."""
    extra = []
    if a.plugins:
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{0,63}(,[A-Za-z][A-Za-z0-9_]{0,63})*", a.plugins):
            fail(f"--plugins takes comma-separated plugin names: {a.plugins!r}")
        extra.append(f"-Pplugins={a.plugins}")
    for kv in a.set:
        key, sep, _ = kv.partition("=")
        if not sep or not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_:.-]*", key):
            fail(f"--set takes KEY=VALUE with a plain key: {kv!r}")
        if key.lower() in RESERVED:
            fail(f"--set {key}: epic-run sets this itself (use --plugins or --keep)")
        extra.append(f"-P{kv}")
    if a.keep:
        if not re.fullmatch(r"[A-Za-z0-9_]+(,[A-Za-z0-9_]+)*", a.keep):
            fail(f"--keep takes comma-separated collection names: {a.keep!r}")
        extra.append(f"-Ppodio:output_include_collections={a.keep}")
    return extra


def eicrecon_argv(events, extra=()):
    return ["eicrecon", "-Pnthreads=1", f"-Pjana:nevents={events}",
            f"-Ppodio:output_file={RECO_OUT}", *extra, SIM_OUT]


def detector_env(config):
    env = dict(os.environ)
    env["DETECTOR_CONFIG"] = config
    return env


def reco_env_and_local(a, config):
    """Environment and config.json record for a reconstruct stage with user plugins or a
    local EICrecon (dev/EICrecon, already active through epic-run's prelude)."""
    env = detector_env(config)
    local = {}
    if a.local_eicrecon_json:
        local["eicrecon"] = json.loads(a.local_eicrecon_json)
    if a.plugins:
        if not a.dry_run and not (a.eicrecon_my and a.local_json):
            fail("--plugins must come through epic-run, which checks the builds")
        if a.eicrecon_my:
            env["EICrecon_MY"] = a.eicrecon_my
        if a.local_json:
            local["plugins"] = json.loads(a.local_json)
    return env, local or None


def collect_hists(run_dir, cfg):
    """Give the plugins' histogram file its run-folder name and record it on the stage."""
    src = os.path.join(run_dir, HISTS_DEFAULT)
    if os.path.exists(src):
        os.replace(src, os.path.join(run_dir, HISTS_OUT))
        cfg["stages"][-1]["histograms"] = HISTS_OUT
        save(run_dir, cfg)


def check_generate(a):
    if a.input or a.gun:
        fail("--generate replaces --input and --gun; give only one of them")
    if a.skip:
        fail("--skip goes with --input; --generate makes exactly --events events")
    if a.generate != "pythia8-dis":
        fail(f"--generate supports pythia8-dis only: '{a.generate}'")
    if (a.beam_config, a.beams) not in BEAM_SPREAD:
        fail(f"--beams must be one of {', '.join(sorted({b for _, b in BEAM_SPREAD}))} (e x p GeV); "
             f"--beam-config hiDiv or hiAcc: '{a.beams}', '{a.beam_config}'")
    if not a.q2_min > 0 or (a.q2_max and a.q2_max <= a.q2_min):
        fail("need 0 < --q2-min < --q2-max (GeV^2)")
    if a.seed > SEED_MAX:
        fail(f"--seed must be at most {SEED_MAX} for Pythia 8")


def cmd_simulate(a):
    if a.events > MAX_EVENTS and not a.large:
        fail(f"{a.events} events is more than {MAX_EVENTS}; ask the user, then pass --large")
    if a.generate:
        check_generate(a)
    elif a.beams or a.q2_min_given or a.q2_max:
        fail("--beams, --q2-min and --q2-max go with --generate pythia8-dis")
    elif not a.input and not (a.gun and a.momentum and (a.theta or a.eta)):
        fail("give --input <hepmc3 file or root:// URL>, --generate pythia8-dis --beams ExP, "
             "or --gun P --momentum MIN[:MAX] with --theta or --eta")
    if a.config is None:
        a.config = f"epic_craterlake_{a.beams}" if a.generate else "epic_craterlake"
    extra = dev_options(a)
    if extra and not a.reconstruct:
        fail("--plugins, --set and --keep apply to reconstruction; add --reconstruct")
    seed = a.seed if a.seed else random.randint(1, SEED_MAX)
    a.seed = seed
    local_epic = json.loads(a.local_epic_json) if a.local_epic_json else None
    if a.dry_run:
        plan = {}
        if a.generate:
            plan["generate"] = generate_argv(a)
            plan["steering"] = pythia_steering(a).splitlines()
            a.input = GEN_OUT
        plan["geometry"] = "dev/epic" if local_epic else "image"
        if a.reconstruct:
            plan["eicrecon"] = "dev/EICrecon" if a.local_eicrecon_json else "image"
        plan["simulate"] = npsim_argv(a, f"$DETECTOR_PATH/{a.config}.xml")
        plan["reconstruct"] = eicrecon_argv(a.events, extra) if a.reconstruct else None
        print(json.dumps(plan))
        return
    det = os.environ.get("DETECTOR_PATH", "")
    xml = os.path.join(det, f"{a.config}.xml")
    if not os.path.isfile(xml):
        fail(f"no detector config {a.config}.xml in {det or '$DETECTOR_PATH (unset)'}")
    cfg = {
        "run_id": os.path.basename(os.path.normpath(a.run_dir)),
        "created_utc": now(),
        "plugin_version": a.plugin_version,
        "workspace_tag": a.workspace_tag,
        "image": image_line(),
        "detector": {"config": a.config, "version": os.environ.get("DETECTOR_VERSION", ""),
                     "path": det},
        "geometry": "dev/epic" if local_epic else "image",
        "events": a.events,
        "seed": seed,
        "input": a.input or {"gun": a.gun, "momentum_gev": a.momentum, "theta_deg": a.theta,
                             "eta": a.eta, "phi_deg": a.phi, "multiplicity": a.multiplicity},
        "stages": [],
    }
    if local_epic:
        cfg["local"] = {"epic": local_epic}
    env = detector_env(a.config)
    if a.generate:
        cfg["input"] = {"generator": "Pythia 8, NC DIS", "beam_effects": "eicSimuBeamEffects (runBeamShapeHepMC)",
                        "beams_gev": a.beams, "beam_config": a.beam_config,
                        "crossing_angle_rad": CROSSING_ANGLE, "q2_min_gev2": a.q2_min,
                        "q2_max_gev2": a.q2_max, "steering": GEN_STEER, "file": GEN_OUT}
        with open(os.path.join(a.run_dir, GEN_STEER), "w") as f:
            f.write(pythia_steering(a))
        if not run_stage(a.run_dir, cfg, "generate", generate_argv(a), GEN_OUT, a.events, env,
                         at_least=True):
            sys.exit(1)
        a.input = GEN_OUT
    if not run_stage(a.run_dir, cfg, "simulate", npsim_argv(a, xml), SIM_OUT, a.events, env):
        sys.exit(1)
    if a.reconstruct:
        renv, local = reco_env_and_local(a, a.config)
        if not run_stage(a.run_dir, cfg, "reconstruct", eicrecon_argv(a.events, extra),
                         RECO_OUT, a.events, renv, local):
            sys.exit(1)
        collect_hists(a.run_dir, cfg)


def cmd_reconstruct(a):
    cfg = load(a.run_dir)
    sim = [s for s in cfg["stages"] if s["name"] == "simulate" and s["status"] == "ok"]
    if not sim:
        fail("this run has no successful simulate stage")
    if any(s["name"] == "reconstruct" and s["status"] == "ok" for s in cfg["stages"]):
        fail(f"already reconstructed; {RECO_OUT} exists (run folders are not overwritten)")
    if image_line() != cfg["image"]:
        fail(f"image changed since simulation ({cfg['image']} -> {image_line()}); "
             "reconstruct in the workspace that made this run")
    if cfg.get("geometry") == "dev/epic":
        now_epic = json.loads(a.local_epic_json) if a.local_epic_json else None
        was = cfg["local"]["epic"]["source_hash"]
        if not now_epic or now_epic["source_hash"] != was:
            fail(f"dev/epic changed since this run was simulated (source hash {was}, now "
                 f"{now_epic['source_hash'] if now_epic else 'none'}); simulate a new run")
    events = sim[-1]["entries"]
    extra = dev_options(a)
    renv, local = reco_env_and_local(a, cfg["detector"]["config"])
    if not run_stage(a.run_dir, cfg, "reconstruct", eicrecon_argv(events, extra), RECO_OUT, events,
                     renv, local):
        sys.exit(1)
    collect_hists(a.run_dir, cfg)


def cmd_analyze(a):
    import awkward as ak
    import numpy as np
    import uproot
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.ticker import MaxNLocator

    cfg = load(a.run_dir)
    reco = os.path.join(a.run_dir, RECO_OUT)
    path = reco if os.path.exists(reco) else os.path.join(a.run_dir, SIM_OUT)
    t = uproot.open(path)["events"]
    keys = set(t.keys(recursive=False))
    summary = {"file": os.path.basename(path), "events": int(t.num_entries), "plots": []}

    def hist(values, name, xlabel, ylabel):
        v = np.asarray(values, dtype=np.float64)
        lo, hi = (float(v.min()), float(v.max())) if v.size else (0.0, 1.0)
        bins = int(np.clip(2 * np.sqrt(v.size), 5, 50))  # readable for 10 entries and for 10k
        if hi - lo < 1e-6 * max(abs(hi), 1.0):  # a fixed-momentum gun: one bar, not a value on a bin edge
            lo, hi, bins = lo - 0.5, hi + 0.5, 1
        plt.figure(); plt.hist(v, bins=bins, range=(lo, hi))
        plt.xlabel(xlabel); plt.ylabel(ylabel); plt.title(f"{v.size} entries")
        plt.gca().yaxis.set_major_locator(MaxNLocator(integer=True))
        plt.savefig(os.path.join(a.run_dir, name)); plt.close()
        summary["plots"].append(name)

    def robust(v, outlier):
        """Small samples: median and a count of |v| > outlier beat mean/std."""
        v = np.asarray(v, dtype=np.float64)
        core = v[np.abs(v) <= outlier]
        q16, q84 = np.percentile(v, [16, 84])  # one tail event can dominate std at n=10
        return {"n": int(v.size), "median": float(np.median(v)), "sigma_68": float((q84 - q16) / 2),
                "n_outliers": int(v.size - core.size), "outlier_cut": outlier,
                "mean_without_outliers": float(core.mean()) if core.size else None,
                "std_without_outliers": float(core.std()) if core.size else None}

    def mag(arr, pre):
        return np.sqrt(arr[pre + ".momentum.x"] ** 2 + arr[pre + ".momentum.y"] ** 2
                       + arr[pre + ".momentum.z"] ** 2)

    mc = t.arrays([f"MCParticles.{f}" for f in
                   ("PDG", "generatorStatus", "momentum.x", "momentum.y", "momentum.z")])
    gen = mc[mc["MCParticles.generatorStatus"] == 1]
    pdg, cnt = np.unique(ak.to_numpy(ak.flatten(gen["MCParticles.PDG"])), return_counts=True)
    summary["generated_pdg_counts"] = {int(k): int(v) for k, v in
                                       sorted(zip(pdg, cnt), key=lambda kv: -kv[1])[:8]}
    p_gen = mag(gen, "MCParticles")
    hist(ak.to_numpy(ak.flatten(p_gen)), "gen_p.png", "generated |p| [GeV]", "particles")

    if "ReconstructedChargedParticles" in keys:
        rc = t.arrays([f"ReconstructedChargedParticles.momentum.{c}" for c in "xyz"])
        p_rec = mag(rc, "ReconstructedChargedParticles")
        summary["reco_charged_per_event"] = float(ak.mean(ak.num(p_rec)))
        single = (ak.num(p_gen) == 1) & (ak.num(p_rec) >= 1)
        if ak.sum(single) > 0:
            dpp = ak.to_numpy((ak.max(p_rec[single], axis=1) - p_gen[single][:, 0])
                              / p_gen[single][:, 0])
            summary["gun_dp_over_p"] = robust(dpp, outlier=0.2)
            hist(dpp, "gun_dp_over_p.png", "(|p| reco - |p| gen) / |p| gen  (leading track)",
                 "events")

    truth, elec = "InclusiveKinematicsTruthBare", "InclusiveKinematicsElectron"
    if truth in keys and elec in keys:
        k = t.arrays([f"{truth}.Q2", f"{truth}.x", f"{elec}.Q2", f"{elec}.x"])
        q2t, q2e = ak.firsts(k[f"{truth}.Q2"]), ak.firsts(k[f"{elec}.Q2"])
        both = ~ak.is_none(q2t) & ~ak.is_none(q2e)
        if ak.sum(both) > 0:
            q2t, q2e = ak.to_numpy(q2t[both]), ak.to_numpy(q2e[both])
            summary["electron_method_Q2_rel"] = robust((q2e - q2t) / q2t, outlier=0.5)
            plt.figure(); plt.loglog(q2t, q2e, "o"); lim = [min(q2t.min(), q2e.min()),
                                                           max(q2t.max(), q2e.max())]
            plt.plot(lim, lim, "k--"); plt.xlabel("Q2 truth [GeV2]")
            plt.ylabel("Q2 electron method [GeV2]")
            plt.savefig(os.path.join(a.run_dir, "q2_electron_vs_truth.png")); plt.close()
            summary["plots"].append("q2_electron_vs_truth.png")

    with open(os.path.join(a.run_dir, "summary.json"), "w") as f:
        json.dump(summary, f, indent=2)
        f.write("\n")
    cfg["stages"].append({"name": "analyze", "status": "ok", "end_utc": now(),
                          "output": "summary.json", "input": summary["file"]})
    save(a.run_dir, cfg)
    print(json.dumps(summary, indent=2))


def main():
    ap = argparse.ArgumentParser(prog="epic_stage.py")
    ap.add_argument("--dry-run", action="store_true")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("simulate")
    s.add_argument("--run-dir", required=True)
    s.add_argument("--config", default=None, help="default epic_craterlake, or epic_craterlake_<beams> with --generate")
    s.add_argument("--events", type=int, default=10)
    s.add_argument("--large", action="store_true")
    s.add_argument("--seed", type=int, default=0)
    s.add_argument("--input")
    s.add_argument("--skip", type=int, default=0)
    s.add_argument("--gun")
    s.add_argument("--momentum", help="GeV, MIN or MIN:MAX")
    s.add_argument("--theta", help="deg, MIN:MAX")
    s.add_argument("--eta", help="MIN:MAX (overrides --theta)")
    s.add_argument("--phi", help="deg, MIN:MAX")
    s.add_argument("--multiplicity", type=int, default=1)
    s.add_argument("--generate", help="pythia8-dis: Pythia 8 NC DIS with EIC beam effects")
    s.add_argument("--beams", help="e x p GeV, for example 10x100")
    s.add_argument("--beam-config", default="hiDiv", choices=["hiDiv", "hiAcc"])
    s.add_argument("--q2-min", type=float, default=None)
    s.add_argument("--q2-max", type=float, default=None)
    s.add_argument("--reconstruct", action="store_true")
    s.add_argument("--workspace-tag", default="")
    s.add_argument("--plugin-version", default="")
    r = sub.add_parser("reconstruct")
    r.add_argument("--run-dir", required=True)
    for q in (s, r):
        q.add_argument("--plugins", help="comma-separated user plugins in $EICrecon_MY")
        q.add_argument("--set", action="append", default=[], help="eicrecon KEY=VALUE, repeatable")
        q.add_argument("--keep", help="extra collections for the output, comma-separated")
        q.add_argument("--eicrecon-my", help=argparse.SUPPRESS)
        q.add_argument("--local-json", help=argparse.SUPPRESS)
        q.add_argument("--local-epic-json", help=argparse.SUPPRESS)
        q.add_argument("--local-eicrecon-json", help=argparse.SUPPRESS)
    z = sub.add_parser("analyze")
    z.add_argument("--run-dir", required=True)
    a = ap.parse_args()
    if a.cmd == "simulate":
        a.q2_min_given = a.q2_min is not None
        if a.q2_min is None:
            a.q2_min = 1.0
    if a.cmd in ("reconstruct", "analyze") and a.dry_run:
        fail("--dry-run applies to simulate only")
    {"simulate": cmd_simulate, "reconstruct": cmd_reconstruct, "analyze": cmd_analyze}[a.cmd](a)


if __name__ == "__main__":
    main()
