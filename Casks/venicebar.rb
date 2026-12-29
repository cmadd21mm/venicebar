cask "venicebar" do
  version "1.5.0"
  sha256 "509df08080fd2861b88664e529dd1db61c163d071cb47e868ba74aff3090a327"

  url "https://github.com/cmadd21mm/venicebar/releases/download/v#{version}/VeniceBar-arm64.zip"
  name "VeniceBar"
  desc "Monitor Venice DIEM balance and epoch resets"
  homepage "https://github.com/cmadd21mm/venicebar"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  app "VeniceBar.app"
end
