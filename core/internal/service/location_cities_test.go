package service

import (
	"testing"

	"github.com/arshia8058/ArshiaVPN/core/internal/serverlist"
)

func TestLocationCitiesListsUsableCitiesPerCountry(t *testing.T) {
	srv := func(host string, quarantined bool) serverlist.Server {
		return serverlist.Server{Hostname: host, Port: 443, Quarantined: quarantined}
	}
	countries := []serverlist.Country{
		{Name: "United States", Code: "us", Cities: []serverlist.City{
			{Name: "New York, NY", Code: "nyc", Servers: []serverlist.Server{srv("a.example", false), srv("b.example", false)}},
			{Name: "Dallas, TX", Code: "dal", Servers: []serverlist.Server{srv("c.example", false)}},
			{Name: "Quarantined City", Code: "qqq", Servers: []serverlist.Server{srv("d.example", true)}},
		}},
		{Name: "Germany", Code: "de", Cities: []serverlist.City{
			{Name: "Frankfurt", Code: "fra", Servers: []serverlist.Server{srv("e.example", false)}},
		}},
	}
	got := locationCities(countries)
	us := got["US"]
	if len(us) != 2 || us[0].Name != "New York, NY" || us[1].Code != "dal" {
		t.Fatalf("US cities = %+v", us)
	}
	if de := got["DE"]; len(de) != 1 || de[0].Name != "Frankfurt" {
		t.Fatalf("DE cities = %+v", de)
	}
}
