package main

import (
	"bufio"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"io"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// testCert returns a self-signed certificate for relay.test.
func testCert(t *testing.T) tls.Certificate {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	template := &x509.Certificate{
		SerialNumber: big.NewInt(1),
		DNSNames:     []string{"relay.test"},
		NotAfter:     time.Now().Add(time.Hour),
	}
	der, err := x509.CreateCertificate(rand.Reader, template, template, &key.PublicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	return tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}
}

// listenPair returns both ends of a loopback TCP connection.
func listenPair(t *testing.T) (net.Conn, net.Conn) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer ln.Close()
	client, err := net.Dial("tcp", ln.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	server, err := ln.Accept()
	if err != nil {
		t.Fatal(err)
	}
	return client, server
}

// A caller that half-closes still reads the target's reply, as ssh does when
// its input ends.
func TestPipePassesHalfClose(t *testing.T) {
	caller, relayIn := listenPair(t)
	relayOut, target := listenPair(t)
	defer caller.Close()
	defer target.Close()
	done := make(chan struct{})
	go func() { pipe(relayIn, relayOut); close(done) }()

	caller.Write([]byte("ping"))
	caller.(*net.TCPConn).CloseWrite()
	got, err := io.ReadAll(target)
	if err != nil || string(got) != "ping" {
		t.Fatalf("target read %q, %v", got, err)
	}
	target.Write([]byte("pong"))
	target.Close()
	got, err = io.ReadAll(caller)
	if err != nil || string(got) != "pong" {
		t.Fatalf("caller read %q, %v", got, err)
	}
	<-done
}

// A TLS serve relays the plaintext both ways, and a caller's close_notify
// reaches the target as the end of its input.
func TestPipeEndsTLS(t *testing.T) {
	cert := testCert(t)
	rawCaller, rawRelayIn := listenPair(t)
	relayIn := tls.Server(rawRelayIn, &tls.Config{Certificates: []tls.Certificate{cert}})
	caller := tls.Client(rawCaller, &tls.Config{ServerName: "relay.test", InsecureSkipVerify: true})
	relayOut, target := listenPair(t)
	defer caller.Close()
	defer target.Close()
	done := make(chan struct{})
	go func() { pipe(relayIn, relayOut); close(done) }()

	if _, err := caller.Write([]byte("ping")); err != nil {
		t.Fatal(err)
	}
	caller.CloseWrite()
	got, err := io.ReadAll(target)
	if err != nil || string(got) != "ping" {
		t.Fatalf("target read %q, %v", got, err)
	}
	target.Write([]byte("pong"))
	target.Close()
	got, err = io.ReadAll(caller)
	if err != nil || string(got) != "pong" {
		t.Fatalf("caller read %q, %v", got, err)
	}
	<-done
}

// startHTTPServe runs an HTTP serve to target behind a TLS listener, as
// tsnet's ListenTLS gives one, and returns its address.
func startHTTPServe(t *testing.T, target string) string {
	t.Helper()
	raw, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	ln := tls.NewListener(raw, &tls.Config{Certificates: []tls.Certificate{testCert(t)}})
	t.Cleanup(func() { ln.Close() })
	go serveInboundHTTP(ln, serve{Name: "test", Target: target}, func(net.Conn) {})
	return raw.Addr().String()
}

// An HTTP serve keeps the Host the caller asked for and tells the target
// the request arrived over TLS from the caller's address, whatever
// X-Forwarded headers the caller sent.
func TestHTTPServeForwardsOrigin(t *testing.T) {
	seen := make(chan *http.Request, 1)
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		seen <- r
	}))
	defer target.Close()
	addr := startHTTPServe(t, strings.TrimPrefix(target.URL, "http://"))

	req, err := http.NewRequest("GET", "https://"+addr+"/path", nil)
	if err != nil {
		t.Fatal(err)
	}
	req.Host = "relay.test:35338"
	req.Header.Set("X-Forwarded-For", "203.0.113.9")
	req.Header.Set("X-Forwarded-Proto", "http")
	client := &http.Client{Transport: &http.Transport{
		TLSClientConfig: &tls.Config{InsecureSkipVerify: true},
	}}
	resp, err := client.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	r := <-seen
	want := map[string]string{
		"Host":              "relay.test:35338",
		"X-Forwarded-Host":  "relay.test:35338",
		"X-Forwarded-Proto": "https",
		"X-Forwarded-For":   "127.0.0.1",
	}
	got := map[string]string{
		"Host":              r.Host,
		"X-Forwarded-Host":  r.Header.Get("X-Forwarded-Host"),
		"X-Forwarded-Proto": r.Header.Get("X-Forwarded-Proto"),
		"X-Forwarded-For":   strings.Join(r.Header.Values("X-Forwarded-For"), ","),
	}
	for name, value := range want {
		if got[name] != value {
			t.Errorf("%s = %q, want %q", name, got[name], value)
		}
	}
}

// An upgraded connection, such as T3 Code's WebSocket, carries bytes both
// ways once the target switches protocols.
func TestHTTPServePassesUpgrade(t *testing.T) {
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		conn, rw, err := http.NewResponseController(w).Hijack()
		if err != nil {
			t.Error(err)
			return
		}
		defer conn.Close()
		rw.WriteString("HTTP/1.1 101 Switching Protocols\r\nUpgrade: test\r\nConnection: Upgrade\r\n\r\n")
		rw.Flush()
		line, _ := rw.ReadString('\n')
		rw.WriteString("echo " + line)
		rw.Flush()
	}))
	defer target.Close()
	addr := startHTTPServe(t, strings.TrimPrefix(target.URL, "http://"))

	conn, err := tls.Dial("tcp", addr, &tls.Config{InsecureSkipVerify: true})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	conn.Write([]byte("GET / HTTP/1.1\r\nHost: relay.test\r\nUpgrade: test\r\nConnection: Upgrade\r\n\r\n"))
	br := bufio.NewReader(conn)
	resp, err := http.ReadResponse(br, nil)
	if err != nil {
		t.Fatal(err)
	}
	if resp.StatusCode != http.StatusSwitchingProtocols {
		t.Fatalf("status %d, want 101", resp.StatusCode)
	}
	conn.Write([]byte("ping\n"))
	line, err := br.ReadString('\n')
	if err != nil || line != "echo ping\n" {
		t.Fatalf("read %q, %v", line, err)
	}
}
