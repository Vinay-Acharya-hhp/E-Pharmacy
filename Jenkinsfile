pipeline {
  agent any

  environment {
    JAVA_HOME   = '/usr/lib/jvm/java-17-openjdk-amd64'
    PATH        = "/usr/lib/jvm/java-17-openjdk-amd64/bin:${env.PATH}"

    AWS_REGION  = 'ap-south-1'
    REGISTRY    = '960233595057.dkr.ecr.ap-south-1.amazonaws.com'
    SERVICE_DIR = 'pharmacy-user-service'
    ECR_REPO    = 'epharmacy/user'
    IMAGE       = "${REGISTRY}/${ECR_REPO}"
    IMAGE_TAG   = "${BUILD_NUMBER}"
  }

  stages {
    stage('Checkout') {
      steps {
        git url: 'https://github.com/Vinay-Acharya-hhp/E-Pharmacy.git', branch: 'main'
      }
    }

    stage('Build and unit test') {
      steps {
        sh '''
          cd ${SERVICE_DIR}
          mvn -B clean verify -Dspring.profiles.active=test
        '''
      }
    }

    stage('Docker build') {
      steps {
        sh '''
          docker build --platform linux/amd64 -t ${IMAGE}:${IMAGE_TAG} ${SERVICE_DIR}/
        '''
      }
    }

    stage('Push to ECR') {
      steps {
        sh '''
          aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${REGISTRY}
          docker push ${IMAGE}:${IMAGE_TAG}
        '''
      }
    }
  }

  post {
    success {
      echo "Pushed ${IMAGE}:${IMAGE_TAG}"
    }
    always {
      sh 'docker rmi ${IMAGE}:${IMAGE_TAG} || true'
      cleanWs()
    }
  }
}

