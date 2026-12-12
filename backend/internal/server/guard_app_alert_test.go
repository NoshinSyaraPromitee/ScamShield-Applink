package server

import (
"context"
"testing"
)

func TestAlertSkipsAppGuardians(t *testing.T) {
s := &fakeSender{}
g := NewGuard(s, nil)
g.guardians["tel:parent"] = []string{"app:device1", "tel:child"}
g.Alert(context.Background(), "tel:parent")
if got := len(sentTo(s, "app:device1")); got != 0 {
t.Fatalf("sent %d SMS to an app guardian", got)
}
if got := len(sentTo(s, "tel:child")); got != 1 {
t.Fatalf("SMS guardian got %d alerts, want 1", got)
}
}