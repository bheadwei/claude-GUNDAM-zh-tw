const path = require('node:path');

module.exports = { root: path.join(process.cwd(), 'src'), ready: Promise.resolve() };
