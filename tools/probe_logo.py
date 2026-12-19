import urllib.request,json
j=json.loads(urllib.request.urlopen("https://itunes.apple.com/lookup?id=1559427531&country=eg",timeout=30).read())
print("== ",j["results"][0]["artworkUrl512"])
