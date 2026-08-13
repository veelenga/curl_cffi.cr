require "./spec_helper"

describe CurlCffi::Session do
  it "persists cookies from responses across requests" do
    session = CurlCffi::Session.new
    session.get(TestServer.url("/set-cookie?name=session_id&value=abc123"))
    response = session.get(TestServer.url("/echo"))
    response.json["headers"]["Cookie"].as_s.should contain "session_id=abc123"
    session.cookies["session_id"].should eq "abc123"
    session.close
  end

  it "merges session headers with request headers, request headers winning" do
    session = CurlCffi::Session.new(headers: {"X-Shared" => "session", "X-Session-Only" => "yes"})
    response = session.get(TestServer.url("/echo"), headers: {"X-Shared" => "request"})
    response.json["headers"]["X-Shared"].should eq "request"
    response.json["headers"]["X-Session-Only"].should eq "yes"
    session.close
  end

  it "follows redirects by default" do
    session = CurlCffi::Session.new
    response = session.get(TestServer.url("/redirect/2"))
    response.status_code.should eq 200
    response.url.should end_with "/echo"
    session.close
  end

  it "returns the redirect response when follow_redirects is disabled" do
    session = CurlCffi::Session.new(follow_redirects: false)
    response = session.get(TestServer.url("/redirect/1"))
    response.status_code.should eq 302
    response.redirect?.should be_true
    session.close
  end

  it "sends explicit cookies without storing them in the session" do
    session = CurlCffi::Session.new
    response = session.get(TestServer.url("/echo"), cookies: {"one_off" => "value"})
    response.json["headers"]["Cookie"].as_s.should contain "one_off=value"
    session.cookies.has_key?("one_off").should be_false
    session.close
  end

  it "closes idempotently" do
    session = CurlCffi::Session.new
    session.close
    session.close
  end

  it "runs concurrent requests without blocking the scheduler" do
    concurrency = 4
    done = Channel(Int32).new
    started = Time.instant
    concurrency.times do
      spawn do
        response = CurlCffi.get(TestServer.url("/slow"))
        done.send(response.status_code)
      end
    end
    concurrency.times { done.receive.should eq 200 }
    (Time.instant - started).should be < (SLOW_RESPONSE_DELAY * concurrency)
  end
end
