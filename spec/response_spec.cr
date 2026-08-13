require "./spec_helper"

describe CurlCffi::Response do
  it "reports success for a 200 status" do
    response = CurlCffi.get(TestServer.url("/status/200"))
    response.success?.should be_true
    response.ok?.should be_true
    response.redirect?.should be_false
    response.client_error?.should be_false
    response.server_error?.should be_false
  end

  it "reports redirect for a 302 status" do
    response = CurlCffi.get(TestServer.url("/status/302"), follow_redirects: false)
    response.redirect?.should be_true
    response.success?.should be_false
    response.ok?.should be_true
  end

  it "reports client error for a 404 status" do
    response = CurlCffi.get(TestServer.url("/status/404"))
    response.client_error?.should be_true
    response.server_error?.should be_false
    response.ok?.should be_false
  end

  it "reports server error for a 500 status" do
    response = CurlCffi.get(TestServer.url("/status/500"))
    response.server_error?.should be_true
    response.client_error?.should be_false
    response.ok?.should be_false
  end

  it "parses json bodies" do
    response = CurlCffi.get(TestServer.url("/echo"))
    parsed = response.json
    parsed["path"].should eq "/echo"
    parsed["method"].should eq "GET"
  end

  it "exposes the content type" do
    response = CurlCffi.get(TestServer.url("/echo"))
    response.content_type.to_s.should contain "application/json"
  end

  it "exposes cookies set by the server" do
    response = CurlCffi.get(TestServer.url("/set-cookie?name=flavor&value=mint"))
    response.cookies["flavor"].should eq "mint"
  end

  it "measures elapsed time" do
    response = CurlCffi.get(TestServer.url("/echo"))
    response.elapsed.should be > Time::Span.zero
  end
end
