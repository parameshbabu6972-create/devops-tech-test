const express = require('express');
const mongoose = require('mongoose');
const morgan = require('morgan');

const app = express();
const port = process.env.PORT || 3000;
const envName = process.env.APP_ENV || 'dev';
const mongoUri = process.env.MONGODB_URI;

if (!mongoUri) {
  console.error('MONGODB_URI environment variable is required');
  process.exit(1);
}

app.use(morgan('combined'));
app.get('/health', (req, res) => res.json({ status: 'ok', env: envName }));

// Connect once at startup
mongoose.connect(mongoUri, { dbName: process.env.MONGO_DB || undefined })
  .then(() => {
    console.log('Connected to MongoDB');
  })
  .catch((err) => {
    console.error('Mongo connection error:', err);
    process.exit(1);
  });

const Cat = mongoose.model('Cat', { name: String });

app.get('/', async (req, res) => {
  try {
    const count = await Cat.countDocuments();
    res.json({
      message: 'Hello from ECS on EC2 behind an ALB!',
      env: envName,
      mongodb_uri_present: !!mongoUri,
      cats_in_db: count
    });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.post('/cats/:name', async (req, res) => {
  try {
    const cat = new Cat({ name: req.params.name });
    await cat.save();
    res.json({ created: cat });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.listen(port, () => {
  console.log(`Server listening on port ${port}`);
});
