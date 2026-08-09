#!/usr/bin/env python3
"""
Aplicación Web para Gestión de Flujo de Firmas
Framework: Flask
"""

from flask import Flask, render_template, request, jsonify, redirect, url_for, flash
import requests
import os
from datetime import datetime
import uuid

app = Flask(__name__)
app.secret_key = 'your-secret-key-change-in-production'

# Configuración de la API Backend
API_BASE_URL = os.environ.get('API_BASE_URL', 'http://localhost:5000')

@app.route('/')
def index():
    """Página principal"""
    return render_template('index.html')

@app.route('/inbox/<user_id>')
def inbox(user_id):
    """Bandeja de entrada de documentos por firmar"""
    try:
        response = requests.get(f'{API_BASE_URL}/api/inbox/{user_id}')
        if response.status_code == 200:
            tasks = response.json()
            return render_template('inbox.html', tasks=tasks, user_id=user_id)
        else:
            flash('Error al cargar la bandeja de entrada', 'error')
            return render_template('inbox.html', tasks=[], user_id=user_id)
    except Exception as e:
        flash(f'Error de conexión: {str(e)}', 'error')
        return render_template('inbox.html', tasks=[], user_id=user_id)

@app.route('/outbox/<user_id>')
def outbox(user_id):
    """Bandeja de salida de documentos firmados"""
    try:
        response = requests.get(f'{API_BASE_URL}/api/outbox/{user_id}')
        if response.status_code == 200:
            tasks = response.json()
            return render_template('outbox.html', tasks=tasks, user_id=user_id)
        else:
            flash('Error al cargar la bandeja de salida', 'error')
            return render_template('outbox.html', tasks=[], user_id=user_id)
    except Exception as e:
        flash(f'Error de conexión: {str(e)}', 'error')
        return render_template('outbox.html', tasks=[], user_id=user_id)

@app.route('/sign/<task_id>', methods=['GET', 'POST'])
def sign_document(task_id):
    """Firmar un documento"""
    if request.method == 'POST':
        user_id = request.form.get('user_id')
        signature_data = request.form.get('signature_data')
        comments = request.form.get('comments')
        ip_address = request.remote_addr
        
        payload = {
            'taskId': task_id,
            'userId': user_id,
            'signatureData': signature_data,
            'comments': comments,
            'ipAddress': ip_address
        }
        
        try:
            response = requests.post(f'{API_BASE_URL}/api/signatures/sign', json=payload)
            if response.status_code == 204:
                flash('Documento firmado exitosamente', 'success')
                return redirect(url_for('inbox', user_id=user_id))
            else:
                flash('Error al firmar el documento', 'error')
        except Exception as e:
            flash(f'Error de conexión: {str(e)}', 'error')
    
    # GET - mostrar formulario
    task_id_clean = str(task_id)
    return render_template('sign.html', task_id=task_id_clean)

@app.route('/reject/<task_id>', methods=['POST'])
def reject_document(task_id):
    """Rechazar un documento"""
    user_id = request.form.get('user_id')
    comments = request.form.get('comments')
    
    payload = {
        'taskId': str(task_id),
        'userId': user_id,
        'comments': comments
    }
    
    try:
        response = requests.post(f'{API_BASE_URL}/api/signatures/reject', json=payload)
        if response.status_code == 204:
            flash('Documento rechazado', 'warning')
        else:
            flash('Error al rechazar el documento', 'error')
    except Exception as e:
        flash(f'Error de conexión: {str(e)}', 'error')
    
    return redirect(url_for('inbox', user_id=user_id))

@app.route('/document/<document_id>')
def view_document(document_id):
    """Ver detalles de un documento"""
    try:
        response = requests.get(f'{API_BASE_URL}/api/documents/{document_id}/published')
        if response.status_code == 200:
            document = response.json()
            return render_template('document.html', document=document)
        else:
            flash('Documento no encontrado o no publicado', 'error')
            return redirect(url_for('index'))
    except Exception as e:
        flash(f'Error de conexión: {str(e)}', 'error')
        return redirect(url_for('index'))

@app.route('/create_document', methods=['GET', 'POST'])
def create_document():
    """Crear un nuevo documento"""
    if request.method == 'POST':
        flow_id = request.form.get('flow_id')
        document_name = request.form.get('document_name')
        document_type = request.form.get('document_type')
        xml_content = request.form.get('xml_content')
        created_by = request.form.get('created_by')
        
        payload = {
            'flowId': flow_id,
            'documentName': document_name,
            'documentType': document_type,
            'XMLContent': xml_content,
            'createdBy': created_by
        }
        
        try:
            response = requests.post(f'{API_BASE_URL}/api/documents', json=payload)
            if response.status_code == 201:
                data = response.json()
                flash(f'Documento creado exitosamente. ID: {data.get("documentId")}', 'success')
                return redirect(url_for('index'))
            else:
                flash('Error al crear el documento', 'error')
        except Exception as e:
            flash(f'Error de conexión: {str(e)}', 'error')
    
    return render_template('create_document.html')

@app.route('/published')
def published_documents():
    """Listar documentos publicados"""
    # Esta ruta necesitaría un endpoint adicional en la API
    return render_template('published.html', documents=[])

if __name__ == '__main__':
    app.run(debug=True, host='0.0.0.0', port=5000)
