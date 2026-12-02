const express = require('express');
const path = require('path');

module.exports = function(app) {
  const dist = path.join(process.env.HOME, 'ggbox-bg2019fixes', 'dist');

  app.use('/ggbox-assets', express.static(dist, {
    index: false
  }));

  app.get('/ggbox', (req, res) => {
    res.sendFile(path.join(dist, 'index.html'));
  });

  app.get('/ggbox/', (req, res) => {
    res.sendFile(path.join(dist, 'index.html'));
  });
};
