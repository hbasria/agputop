class Agputop < Formula
  desc "Apple Silicon GPU Monitor"
  homepage "https://github.com/hbasria/agputop"
  url "https://github.com/hbasria/agputop/archive/refs/tags/0.1.0.tar.gz"
  # This sha256 will need to be updated when the actual v1.0.0 tag is created
  sha256 "d5558cd419c8d46bdc958064cb97f963d1ea793866414c025906ec15033512ed"
  license "MIT" # Assuming MIT, update if different

  depends_on xcode: ["14.0", :build]
  depends_on macos: :ventura

  def install
    system "swift", "build", "-c", "release", "--disable-sandbox"
    bin.install ".build/release/agputop"
  end

  def caveats
    <<~EOS
      To run agputop and collect real metrics without using sudo every time,
      you need to grant passwordless access to powermetrics.

      You can do this by running the following commands (you will be prompted for your password once):
      
      echo "#{ENV["USER"]} ALL=(root) NOPASSWD: /usr/bin/powermetrics" | sudo tee /etc/sudoers.d/agputop > /dev/null
      sudo chmod 440 /etc/sudoers.d/agputop
    EOS
  end

  test do
    system "#{bin}/agputop", "--help"
  end
end
