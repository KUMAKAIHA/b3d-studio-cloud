self.onmessage = e => {
  self.postMessage(JSON.stringify({coi: self.crossOriginIsolated, href: self.location.href, proto: self.location.protocol}));
};
