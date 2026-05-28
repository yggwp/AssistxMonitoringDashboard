# AssistX Monitoring Dashboard

This repository contains the source code for the AssistX web dashboard and backend server. It serves as the central hub for monitoring PC clients, managing projects, and viewing system performance in real-time.

## Tech Stack
- Backend: Python with Flask
- Frontend: HTML, CSS, JavaScript
- Real-time updates: Server-Sent Events (SSE)

## Project Structure
- app.py: The main Flask application and API endpoints.
- templates/: HTML templates for the web interface.
- static/: CSS, JavaScript, and image assets.
- client/: Scripts used to connect PC clients to the monitoring system.

## Setup Instructions
1. Clone this repository to your local machine or server.
2. Ensure you have Python installed.
3. Install the required dependencies:
   pip install -r requirements.txt
4. Run the application:
   python app.py
5. The dashboard will be accessible at http://localhost:5000 (or your server's IP address).

## Version Information
Current version: v1.2.0

## License
Copyright (c) 2026. All rights reserved.
