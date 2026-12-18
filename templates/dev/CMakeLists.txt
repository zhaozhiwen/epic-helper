# Builds the @NAME@ plugin against the EICrecon in the image.
# EICrecon_MY must be set before cmake: `cmake --install` puts @NAME@.so in $EICrecon_MY/plugins.
cmake_minimum_required(VERSION 3.24)
project(@NAME@ CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(EICrecon REQUIRED)
add_library(@NAME@ SHARED @NAME@.cc)
# EICrecon's headers (services/, extensions/) sit one level down and no linked target adds them.
target_include_directories(@NAME@ PRIVATE ${EICrecon_INCLUDE_DIR}/EICrecon)
target_link_libraries(@NAME@ PRIVATE JANA::jana2_shared_lib EDM4EIC::edm4eic podio::podio spdlog::spdlog
                      ROOT::Core ROOT::RIO ROOT::Hist)
set_target_properties(@NAME@ PROPERTIES PREFIX "" SUFFIX ".so")
install(TARGETS @NAME@ LIBRARY DESTINATION ${USER_PLUGIN_OUTPUT_DIRECTORY})
