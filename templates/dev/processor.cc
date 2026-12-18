// @NAME@: an analysis plugin. It sees every reconstructed event and fills histograms
// into the shared file named by -Phistsfile (epic-run writes it as hists.root in the run folder).
#include <JANA/JApplication.h>
#include <JANA/JEvent.h>
#include <JANA/JEventProcessor.h>
#include <edm4eic/ReconstructedParticleCollection.h>
#include <services/rootfile/RootFile_service.h>
#include <TDirectory.h>
#include <TH1D.h>
#include <cmath>
#include <iostream>
#include <mutex>

class @NAME@Processor : public JEventProcessor {
  TH1D* m_p = nullptr;
  long m_events = 0;
  std::mutex m_fill_mutex;

public:
  @NAME@Processor() { SetTypeName(NAME_OF_THIS); }

  void Init() override {
    auto* file = GetApplication()->GetService<RootFile_service>()->GetHistFile();
    m_p = new TH1D("@NAME@_p", "charged particles;p [GeV];entries", 50, 0, 10);
    m_p->SetDirectory(file);
  }

  // JANA may call Process from several threads at once (eicrecon -Pnthreads>1), so
  // read the event freely but hold a lock while filling shared histograms.
  void Process(const std::shared_ptr<const JEvent>& event) override {
    const auto& particles = *event->GetCollection<edm4eic::ReconstructedParticle>("ReconstructedChargedParticles");
    std::lock_guard<std::mutex> lock(m_fill_mutex);
    for (const auto& p : particles) {
      const auto m = p.getMomentum();
      m_p->Fill(std::sqrt(m.x * m.x + m.y * m.y + m.z * m.z));
    }
    ++m_events;
  }

  void Finish() override {
    std::cout << "@NAME@: " << m_events << " events, " << m_p->GetEntries() << " charged particles, mean p "
              << m_p->GetMean() << " GeV" << std::endl;
  }
};

extern "C" void InitPlugin(JApplication* app) {
  InitJANAPlugin(app);
  app->Add(new @NAME@Processor);
}
