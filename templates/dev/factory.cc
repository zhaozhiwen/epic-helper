// @NAME@: a plugin that adds a new collection, @NAME@HighMomentumParticles: the charged
// particles above pMin. Change the cut at run time with
//   --set @NAME@:@NAME@HighMomentumParticles:pMin=<GeV>
// and write the collection to the output with --keep @NAME@HighMomentumParticles.
#include <JANA/JApplication.h>
#include <edm4eic/ReconstructedParticleCollection.h>
#include <extensions/jana/JOmniFactory.h>
#include <extensions/jana/JOmniFactoryGeneratorT.h>
#include <cmath>

struct @NAME@Config {
  double pMin = 1.0;  // GeV
};

class @NAME@_factory : public JOmniFactory<@NAME@_factory, @NAME@Config> {
  PodioInput<edm4eic::ReconstructedParticle> m_in{this};
  PodioOutput<edm4eic::ReconstructedParticle> m_out{this};
  ParameterRef<double> m_pMin{this, "pMin", config().pMin, "minimum momentum [GeV]"};

public:
  void Configure() {}

  void Process(int32_t /*run*/, uint64_t /*event*/) {
    // A subset collection points at the input particles instead of copying them.
    // Read it with the podio reader; plain uproot sees only <name>_objIdx.
    m_out()->setSubsetCollection();
    for (const auto& p : *m_in()) {
      const auto m = p.getMomentum();
      if (std::sqrt(m.x * m.x + m.y * m.y + m.z * m.z) > config().pMin) {
        m_out()->push_back(p);
      }
    }
  }
};

extern "C" void InitPlugin(JApplication* app) {
  InitJANAPlugin(app);
  app->Add(new JOmniFactoryGeneratorT<@NAME@_factory>(
      "@NAME@HighMomentumParticles", {"ReconstructedChargedParticles"}, {"@NAME@HighMomentumParticles"},
      {.pMin = 1.0}, app));
}
