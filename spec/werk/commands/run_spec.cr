require "../../spec_helper"

private def run_with_config(yaml : String, args = [] of String) : Int32
  file = File.tempfile("werk", ".yml", &.print(yaml))
  Werk::Commands::Run.run(["-c", file.path] + args)
ensure
  file.try &.delete
end

describe Werk::Commands::Run do
  it "returns 0 when all jobs succeed" do
    run_with_config(%(
      jobs:
        main:
          executor: local
          needs:
            - dep
          commands:
            - "true"
        dep:
          executor: local
          commands:
            - "true"
    )).should eq 0
  end

  it "returns 1 when a job fails" do
    run_with_config(%(
      jobs:
        main:
          executor: local
          commands:
            - exit 3
    )).should eq 1
  end

  it "returns 1 when a dependency fails" do
    run_with_config(%(
      jobs:
        main:
          executor: local
          needs:
            - dep
          commands:
            - "true"
        dep:
          executor: local
          commands:
            - exit 1
    )).should eq 1
  end

  it "returns 0 when only a can_fail job fails" do
    run_with_config(%(
      jobs:
        main:
          executor: local
          needs:
            - flaky
          commands:
            - "true"
        flaky:
          executor: local
          can_fail: true
          commands:
            - exit 2
    )).should eq 0
  end

  it "runs the target given as an argument" do
    run_with_config(%(
      jobs:
        main:
          executor: local
          commands:
            - exit 1
        other:
          executor: local
          commands:
            - "true"
    ), ["other"]).should eq 0
  end
end
