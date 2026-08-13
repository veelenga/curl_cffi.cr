require "./spec_helper"

describe CurlCffi do
  it "performs a simple get request" do
    response = CurlCffi.get(TestServer.url("/echo"))
    response.status_code.should eq 200
    response.json["method"].should eq "GET"
  end

  it "appends query params to the request" do
    response = CurlCffi.get(TestServer.url("/echo"), params: {"foo" => "bar", "baz" => "qux"})
    query = response.json["query"].as_s
    query.should contain "foo=bar"
    query.should contain "baz=qux"
  end

  it "sends custom request headers" do
    response = CurlCffi.get(TestServer.url("/echo"), headers: {"X-Test" => "hello"})
    response.json["headers"]["X-Test"].should eq "hello"
  end

  it "posts form data as urlencoded" do
    response = CurlCffi.post(TestServer.url("/echo"), form: {"a" => "1", "b" => "2"})
    response.json["content_type"].as_s.should contain "application/x-www-form-urlencoded"
    body = response.json["body"].as_s
    body.should contain "a=1"
    body.should contain "b=2"
  end

  it "posts json with the matching content type" do
    response = CurlCffi.post(TestServer.url("/echo"), json: {"name" => "crystal", "stars" => 1})
    response.json["content_type"].as_s.should contain "application/json"
    echoed = JSON.parse(response.json["body"].as_s)
    echoed["name"].should eq "crystal"
    echoed["stars"].should eq 1
  end

  it "posts a raw body string" do
    response = CurlCffi.post(TestServer.url("/echo"), body: "raw payload")
    response.json["body"].should eq "raw payload"
  end

  it "sends put requests" do
    response = CurlCffi.put(TestServer.url("/echo"), body: "data")
    response.json["method"].should eq "PUT"
  end

  it "sends patch requests" do
    response = CurlCffi.patch(TestServer.url("/echo"), body: "data")
    response.json["method"].should eq "PATCH"
  end

  it "sends delete requests" do
    response = CurlCffi.delete(TestServer.url("/echo"))
    response.json["method"].should eq "DELETE"
  end

  it "sends head requests without reading a body" do
    response = CurlCffi.head(TestServer.url("/echo"))
    response.status_code.should eq 200
    response.body.should be_empty
  end

  it "sends requests with an explicit method" do
    response = CurlCffi.request("GET", TestServer.url("/echo"))
    response.json["method"].should eq "GET"
  end

  it "returns error statuses without raising" do
    response = CurlCffi.get(TestServer.url("/status/404"))
    response.status_code.should eq 404
    response.client_error?.should be_true
    response.ok?.should be_false
  end

  it "raises ConnectionError when the connection is refused" do
    expect_raises(CurlCffi::ConnectionError) do
      CurlCffi.get("http://127.0.0.1:1", timeout: 2.seconds)
    end
  end

  it "raises Timeout when the request exceeds the timeout" do
    expect_raises(CurlCffi::Timeout) do
      CurlCffi.get(TestServer.url("/slow"), timeout: 200.milliseconds)
    end
  end

  it "raises InvalidTarget for an unknown impersonation target" do
    expect_raises(CurlCffi::InvalidTarget) do
      CurlCffi.get(TestServer.url("/echo"), impersonate: "nosuchbrowser999")
    end
  end
end
